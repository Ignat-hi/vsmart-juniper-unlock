#!/bin/bash
# wsl_twrp_build_debian.sh — Debian forky/sid (WSL2) port of wsl_twrp_build.sh
# Build TWRP 3.7.1_12 (twrp-12.1) for the Vsmart Joy 4 (juniper, SM6125) inside the
# WSL2 distro `Debian`, run as root:
#
#   wsl.exe -d Debian -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/wsl_twrp_build_debian.sh
#
# Differences from the original wsl_twrp_build.sh (Ubuntu 22.04):
#   * packages: openjdk-11-jdk (gone from Debian) -> Temurin JDK 11 at /usr/lib/jvm/java-11-openjdk-amd64
#     (installed by wsl_debian_provision.sh); libxml2 -> libxml2-16 + libxml2-dev; libtinfo5 dropped
#     (ncurses 6 libtinfo6 present); added m4, perl, pngcrush.
#   * Java detection also accepts /opt/temurin11.
#   * repo sync: up to 10 attempts with growing backoff and per-attempt `timeout 2400`; job count
#     steps down 4 -> 3 -> 2 -> 1 to stay under googlesource's anonymous 429/RESOURCE_EXHAUSTED quota.
#   * Default workdir should be overridden to ext4: TWRP_WORKDIR=/root/twrp (fast, case-sensitive).
#
# Idempotent / resumable: each stage checks its own marker and is skipped when already done.
# An flock on /tmp/wsl_twrp_build.lock (ext4, inside the distro) prevents concurrent runs
# (a second invocation waits, then resumes/skips).
#
# Env overrides:
#   TWRP_WORKDIR       work dir (default: /mnt/e/wsl/twrp; probed for exec/symlink/case; if the
#                      probe fails the script falls back to ext4 /root/twrp per plan §4)
#   TWRP_DEVICE_TREE   device tree source (default /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/device_tree_juniper)
#   TWRP_REFS          reference blobs (default .../vsmart/refs)
#   TWRP_LOG_DIR       log/status dir (default /mnt/e/wsl)
#   TWRP_CCACHE_DIR    ccache dir (default /mnt/e/wsl/ccache)
#   TWRP_BRANCH        manifest branch (default twrp-12.1)
#   TWRP_JOBS          mka -j value (default min(nproc, 12) per plan §4)
#   TWRP_LUNCH         explicit lunch target (default auto-detect, fallback twrp_juniper-eng)
#   TWRP_FORCE_INIT=1 / TWRP_FORCE_SYNC=1 / TWRP_SKIP_APT=1

set -uo pipefail

export PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C
export LANG=C
export ALLOW_MISSING_DEPENDENCIES=true

TIMESTAMP() { date -u +%Y-%m-%dT%H:%M:%SZ; }

LOG_DIR="${TWRP_LOG_DIR:-/mnt/e/wsl}"
BUILD_LOG="$LOG_DIR/twrp_build.log"
STATUS_FILE="$LOG_DIR/twrp_build_status.txt"
FINAL_IMAGE_PTR="$LOG_DIR/twrp_final_image.txt"
LOCK_FILE="${TWRP_LOCK_FILE:-/tmp/wsl_twrp_build.lock}"
DEVICE_TREE_SRC="${TWRP_DEVICE_TREE:-/mnt/c/Users/Ignat/Downloads/Experiment/vsmart/device_tree_juniper}"
REFS_DIR="${TWRP_REFS:-/mnt/c/Users/Ignat/Downloads/Experiment/vsmart/refs}"
VERIFY_PY="${TWRP_VERIFY_PY:-/mnt/c/Users/Ignat/Downloads/Experiment/vsmart/verify_twrp_image.py}"
CCACHE_DIR="${TWRP_CCACHE_DIR:-/mnt/e/wsl/ccache}"
BRANCH="${TWRP_BRANCH:-twrp-12.1}"
MANIFEST_URL="https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git"
REPO_URL="https://storage.googleapis.com/git-repo-downloads/repo"
REQUESTED_WORKDIR="${TWRP_WORKDIR:-/mnt/e/wsl/twrp}"

WORKDIR=""
FINAL_IMAGE_LOCAL=""
FINAL_IMAGE_WINDOWS=""
CURRENT_STEP="startup"

mkdir -p "$LOG_DIR" || { echo >&2 "FATAL: cannot create log dir $LOG_DIR"; exit 1; }

log() { printf '[%s] %s\n' "$(TIMESTAMP)" "$*" | tee -a "$BUILD_LOG"; }
die() { log "ERROR: $*"; exit 1; }

run_logged() {
  "$@" 2>&1 | tee -a "$BUILD_LOG"
  return "${PIPESTATUS[0]}"
}

to_windows_path() {
  local p="$1"
  case "$p" in
    /mnt/e/*) p="${p#/mnt/e/}"; printf 'E:\\%s' "${p//\//\\}" ;;
    /mnt/c/*) p="${p#/mnt/c/}"; printf 'C:\\%s' "${p//\//\\}" ;;
    *) printf '' ;;
  esac
}

# --------------------------------------------------------------------------- lock
exec 9>"$LOCK_FILE" || { echo >&2 "FATAL: cannot open lock $LOCK_FILE"; exit 1; }
if ! flock -n 9; then
  echo "[$(TIMESTAMP)] another wsl_twrp_build.sh instance holds $LOCK_FILE; waiting..." | tee -a "$BUILD_LOG"
  flock 9
fi
rm -f "$STATUS_FILE" "$FINAL_IMAGE_PTR" 2>/dev/null || true

on_exit() {
  local rc=$?
  if [ "$rc" -eq 0 ] && [ -n "$FINAL_IMAGE_LOCAL" ] && [ -f "$FINAL_IMAGE_LOCAL" ]; then
    {
      printf 'workdir=%s\n' "$WORKDIR"
      printf 'local=%s\n' "$FINAL_IMAGE_LOCAL"
      printf 'windows=%s\n' "$FINAL_IMAGE_WINDOWS"
      printf 'sha256=%s\n' "$(sha256sum "$FINAL_IMAGE_LOCAL" 2>/dev/null | awk '{print $1}')"
    } > "$FINAL_IMAGE_PTR.tmp" && mv "$FINAL_IMAGE_PTR.tmp" "$FINAL_IMAGE_PTR"
  fi
  {
    printf 'rc=%s\n' "$rc"
    printf 'step=%s\n' "$CURRENT_STEP"
    printf 'workdir=%s\n' "$WORKDIR"
    printf 'image_local=%s\n' "$FINAL_IMAGE_LOCAL"
    printf 'image_windows=%s\n' "$FINAL_IMAGE_WINDOWS"
    printf 'finished=%s\n' "$(TIMESTAMP)"
  } > "$STATUS_FILE.tmp" && mv "$STATUS_FILE.tmp" "$STATUS_FILE"
  log "=== TWRP_BUILD_DONE rc=$rc step=$CURRENT_STEP $(TIMESTAMP) ==="
}
trap on_exit EXIT

log "=== TWRP_BUILD_START $(TIMESTAMP) ==="
log "host: $(uname -a) | nproc=$(nproc) | mem: $(free -m 2>/dev/null | awk '/Mem:/{print $2" MiB total, "$7" MiB avail"}' || echo unknown)"
log "args: BRANCH=$BRANCH WORKDIR_REQ=$REQUESTED_WORKDIR DEVICE_TREE_SRC=$DEVICE_TREE_SRC REFS_DIR=$REFS_DIR LOG_DIR=$LOG_DIR"

# --------------------------------------------------------------------------- inputs
CURRENT_STEP="check-inputs"
[ -d "$DEVICE_TREE_SRC" ] || die "device tree directory not found: $DEVICE_TREE_SRC (materialize vsmart/device_tree_juniper first)"
[ -f "$DEVICE_TREE_SRC/BoardConfig.mk" ] || die "device tree incomplete: $DEVICE_TREE_SRC/BoardConfig.mk missing"
[ -f "$DEVICE_TREE_SRC/prebuilt/Image.gz" ] || log "WARN: $DEVICE_TREE_SRC/prebuilt/Image.gz missing (build will fail)"
[ -f "$DEVICE_TREE_SRC/prebuilt/dtbo.img" ] || log "WARN: $DEVICE_TREE_SRC/prebuilt/dtbo.img missing (build will fail)"
[ -d "$DEVICE_TREE_SRC/prebuilt/dtb" ] || log "WARN: $DEVICE_TREE_SRC/prebuilt/dtb/ missing (build will fail)"
[ -d "$REFS_DIR" ] || log "WARN: refs dir $REFS_DIR missing; in-WSL verification will be skipped"
log "device tree source: $(find "$DEVICE_TREE_SRC" -type f 2>/dev/null | wc -l) files; prebuilt: $(ls "$DEVICE_TREE_SRC/prebuilt" 2>/dev/null | tr '\n' ' ')"

# --------------------------------------------------------------------------- work dir + fs probe
CURRENT_STEP="workdir"
probe_fs() {
  local dir="$1" p ok=0
  mkdir -p "$dir" 2>/dev/null || return 1
  p="$dir/.fs_probe.$$"
  mkdir -p "$p" 2>/dev/null || return 1
  printf '#!/bin/sh\nexit 0\n' > "$p/exec.sh" 2>/dev/null && chmod +x "$p/exec.sh" 2>/dev/null && "$p/exec.sh" 2>/dev/null || ok=1
  if [ "$ok" -eq 0 ]; then
    ln -s exec.sh "$p/link.sh" 2>/dev/null && [ -L "$p/link.sh" ] || ok=2
  fi
  if [ "$ok" -eq 0 ]; then
    : > "$p/CaseProbe" 2>/dev/null
    if [ -e "$p/caseprobe" ]; then ok=3; fi
  fi
  rm -rf "$p" 2>/dev/null || true
  return "$ok"
}

if [ -n "${TWRP_WORKDIR:-}" ]; then
  WORKDIR="$REQUESTED_WORKDIR"
  mkdir -p "$WORKDIR" || die "cannot create TWRP_WORKDIR=$WORKDIR"
  log "workdir (explicit TWRP_WORKDIR): $WORKDIR fs=$(stat -f -c %T "$WORKDIR" 2>/dev/null || echo unknown)"
else
  probe_fs "$REQUESTED_WORKDIR"; fsprobe=$?
  if [ "$fsprobe" -eq 0 ]; then
    WORKDIR="$REQUESTED_WORKDIR"
    log "workdir: $WORKDIR fs=$(stat -f -c %T "$WORKDIR" 2>/dev/null || echo unknown) (exec/symlink/case probe OK)"
  else
    log "WARN: $REQUESTED_WORKDIR failed filesystem probe (rc=$fsprobe: 1=noexec 2=no-symlink 3=case-insensitive); falling back to ext4 /root/twrp per plan §4"
    WORKDIR="/root/twrp"
    mkdir -p "$WORKDIR" || die "cannot create fallback workdir $WORKDIR"
    log "workdir: $WORKDIR fs=$(stat -f -c %T "$WORKDIR" 2>/dev/null || echo unknown)"
  fi
fi

avail_kb=$(df -Pk "$LOG_DIR" 2>/dev/null | awk 'NR==2 {print $4}')
if [ -n "${avail_kb:-}" ]; then
  log "free space: $LOG_DIR has $((avail_kb / 1024 / 1024)) GiB (plan: 40-70 GB peak needed on E:)"
  [ "$avail_kb" -ge 45000000 ] || log "WARN: less than ~45 GiB free on $LOG_DIR; source+out+ccache may not fit"
fi

# --------------------------------------------------------------------------- packages
CURRENT_STEP="packages"
install_packages() {
  local mandatory=(bc bison build-essential ccache curl flex git git-lfs gnupg gperf m4 perl
    g++-multilib gcc-multilib libc6-dev-i386 libncurses-dev libelf-dev libssl-dev
    libxml2-16 libxml2-dev libxml2-utils lz4 lzop rsync schedtool squashfs-tools xsltproc pngcrush
    zip unzip zlib1g-dev python3 python-is-python3 cpio file wget android-sdk-libsparse-utils
    dosfstools e2fsprogs device-tree-compiler patch diffutils kmod)
  local optional=(lib32z1-dev lib32ncurses-dev)
  local missing_m=() missing_o=() p

  for p in "${mandatory[@]}"; do
    if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
      missing_m+=("$p")
    fi
  done
  for p in "${optional[@]}"; do
    if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
      missing_o+=("$p")
    fi
  done

  if [ "${#missing_m[@]}" -eq 0 ] && [ "${#missing_o[@]}" -eq 0 ]; then
    log "all build packages already installed"
    return 0
  fi
  log "missing mandatory packages: ${missing_m[*]:-none}"
  log "missing optional packages: ${missing_o[*]:-none}"

  if ! dpkg --print-foreign-architectures 2>/dev/null | grep -qx i386; then
    run_logged dpkg --add-architecture i386 || log "WARN: dpkg --add-architecture i386 failed"
  fi
  run_logged apt-get update -qq || log "WARN: apt-get update returned nonzero"

  if [ "${#missing_m[@]}" -gt 0 ]; then
    if ! run_logged apt-get install -y --no-install-recommends "${missing_m[@]}"; then
      log "WARN: bulk install failed; retrying mandatory packages individually"
      for p in "${missing_m[@]}"; do
        run_logged apt-get install -y --no-install-recommends "$p" || die "mandatory package failed to install: $p"
      done
    fi
  fi
  for p in "${missing_o[@]}"; do
    run_logged apt-get install -y --no-install-recommends "$p" || log "WARN: optional package unavailable (ignored): $p"
  done
  log "package check complete"
}

if [ "${TWRP_SKIP_APT:-0}" = "1" ]; then
  log "TWRP_SKIP_APT=1: skipping package check"
else
  install_packages
fi

# Java 11 (AOSP 12.1 requires it): OpenJDK 11 package if present, else Temurin (/opt/temurin11)
JAVA11_HOME=""
for jd in /usr/lib/jvm/java-11-openjdk-amd64 /opt/temurin11 /usr/lib/jvm/*11*; do
  if [ -x "$jd/bin/java" ]; then JAVA11_HOME="$jd"; break; fi
done
if [ -n "$JAVA11_HOME" ]; then
  export JAVA_HOME="$JAVA11_HOME"
  export PATH="$JAVA_HOME/bin:$PATH"
  update-alternatives --set java "$JAVA_HOME/bin/java" >/dev/null 2>&1 || true
  update-alternatives --set javac "$JAVA_HOME/bin/javac" >/dev/null 2>&1 || true
  log "java: $("$JAVA_HOME/bin/java" -version 2>&1 | head -n1) (JAVA_HOME=$JAVA_HOME)"
else
  log "WARN: OpenJDK 11 not found (checked /usr/lib/jvm/java-11-openjdk-amd64, /opt/temurin11); java=$(command -v java || echo none)"
fi

# repo tool
if ! command -v repo >/dev/null 2>&1; then
  log "repo tool missing; downloading launcher to /usr/local/bin/repo"
  run_logged curl -fsSL -o /usr/local/bin/repo "$REPO_URL" || die "repo tool download failed"
  chmod a+x /usr/local/bin/repo || die "chmod /usr/local/bin/repo failed"
fi
log "repo tool: $(command -v repo) ($(repo --version 2>&1 | head -n1 || true))"

# git config
git config --global --add safe.directory '*'
git config --global user.name "${GIT_USER_NAME:-builder}"
git config --global user.email "${GIT_USER_EMAIL:-builder@localhost}"
log "git config: safe.directory='*' user=$(git config --global user.name) <$(git config --global user.email)>"

# --------------------------------------------------------------------------- ccache
CURRENT_STEP="ccache"
if mkdir -p "$CCACHE_DIR" 2>/dev/null && [ -w "$CCACHE_DIR" ] && command -v ccache >/dev/null 2>&1; then
  if CCACHE_DIR="$CCACHE_DIR" ccache -M 20G >>"$BUILD_LOG" 2>&1 && CCACHE_DIR="$CCACHE_DIR" ccache -s >>"$BUILD_LOG" 2>&1; then
    export USE_CCACHE=1
    export CCACHE_DIR
    export CCACHE_EXEC="$(command -v ccache)"
    export CCACHE_MAXSIZE=20G
    log "ccache enabled: dir=$CCACHE_DIR exec=$CCACHE_EXEC max=20G"
  else
    log "WARN: ccache self-test on $CCACHE_DIR failed; building without ccache"
  fi
else
  log "WARN: ccache dir $CCACHE_DIR unusable or ccache missing; building without ccache"
fi

cd "$WORKDIR" || die "cannot cd to workdir $WORKDIR"

# --------------------------------------------------------------------------- repo init
CURRENT_STEP="repo init"
if [ -d .repo ] && [ -f .repo/manifest.xml ] && [ -z "${TWRP_FORCE_INIT:-}" ]; then
  log "repo already initialized (manifest: $(readlink -f .repo/manifest.xml 2>/dev/null || echo '?')); skipping repo init"
else
  if [ -n "${TWRP_FORCE_INIT:-}" ]; then
    log "TWRP_FORCE_INIT set: re-initializing repo"
    rm -rf .repo
  fi
  log "repo init --depth=1 -u $MANIFEST_URL -b $BRANCH"
  if ! run_logged repo init --depth=1 -u "$MANIFEST_URL" -b "$BRANCH"; then
    log "WARN: repo init --depth=1 failed; retrying plain repo init (fallback)"
    if [ -d .repo ] && [ ! -f .repo/manifest.xml ]; then rm -rf .repo; fi
    run_logged repo init -u "$MANIFEST_URL" -b "$BRANCH" || die "repo init failed (both --depth=1 and plain)"
  fi
  [ -f .repo/manifest.xml ] || die "repo init finished but .repo/manifest.xml is missing"
  log "repo init done (manifest: $(readlink -f .repo/manifest.xml 2>/dev/null || echo '?'))"
fi

# --------------------------------------------------------------------------- repo sync
CURRENT_STEP="repo sync"
SYNC_MARK="$WORKDIR/.twrp_sync_done"
if [ -f "$SYNC_MARK" ] && [ -d build/make ] && [ -d bootable/recovery ] && [ -z "${TWRP_FORCE_SYNC:-}" ]; then
  log "repo sync already complete (marker $SYNC_MARK: $(cat "$SYNC_MARK")); skipping (TWRP_FORCE_SYNC=1 to re-sync)"
else
  # -j20 (nproc) tripped googlesource's anonymous "short term server-time rate limit"
  # (HTTP 429 shared/shared_anonymous). On Debian forky the same thing happens under
  # concurrency, so: low job count stepping down 4->3->2->1, each attempt bounded by
  # `timeout 2400`, and up to 10 attempts with growing backoff. repo sync resumes where
  # it left off (already-fetched projects are skipped), so a failed attempt is not lost.
  JOBS="${TWRP_SYNC_JOBS:-4}"
  sync_ok=0
  sleeps=(30 60 120 180 240 300 300 300 300 300)
  jobs_seq=("$JOBS" 3 2 2 1 1 1 1 1 1)
  for i in 0 1 2 3 4 5 6 7 8 9; do
    attempt=$((i + 1))
    j="${jobs_seq[$i]:-1}"
    log "repo sync attempt $attempt/10: repo sync -c -j$j --force-sync --no-clone-bundle --no-tags (timeout 2400s)"
    if timeout 2400 repo sync -c -j"$j" --force-sync --no-clone-bundle --no-tags 2>&1 | tee -a "$BUILD_LOG"; then
      sync_ok=1
      break
    fi
    rrc=${PIPESTATUS[0]}
    log "WARN: repo sync attempt $attempt failed rc=$rrc (jobs=$j); sleeping ${sleeps[$i]:-300}s before retry"
    sleep "${sleeps[$i]:-300}"
  done
  if [ "$sync_ok" = 1 ]; then
    TIMESTAMP > "$SYNC_MARK"
    log "repo sync complete; marker written: $SYNC_MARK"
  else
    die "repo sync failed after 10 attempts; rerun the script to resume"
  fi
fi
[ -f build/envsetup.sh ] || die "build/envsetup.sh missing after sync; tree looks incomplete"
log "source tree: $(du -sh "$WORKDIR" 2>/dev/null | awk '{print $1}') in $WORKDIR"

# --------------------------------------------------------------------------- device tree
CURRENT_STEP="device tree"
log "installing device tree: $DEVICE_TREE_SRC -> $WORKDIR/device/vsmart/juniper"
mkdir -p device/vsmart || die "cannot mkdir device/vsmart"
rm -rf device/vsmart/juniper || die "cannot remove old device/vsmart/juniper"
cp -a "$DEVICE_TREE_SRC" device/vsmart/juniper || die "cp device tree failed"
[ -f device/vsmart/juniper/BoardConfig.mk ] || die "copied device tree has no BoardConfig.mk"
# build-compat patch for the copied tree only (the source device_tree_juniper stays untouched,
# verify_device_tree.py keeps validating it with csc): build/make/core/config.mk:907 only accepts
# "system vendor product system_ext odm vendor_dlkm odm_dlkm" in BOARD_*_PARTITION_LIST, but the
# stock phone has an extra "csc" logical partition in super. recoveryimage does not build super,
# so drop csc from the build-time partition list (fstab/twrp.flags keep csc).
if grep -q '^BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST' device/vsmart/juniper/BoardConfig.mk; then
  sed -i 's/^BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST :=.*/BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product/' device/vsmart/juniper/BoardConfig.mk
  grep -q '^BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product$' device/vsmart/juniper/BoardConfig.mk \
    || die "BoardConfig csc build-compat patch failed"
  log "build-compat: BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product (csc dropped; config.mk rejects unknown partition names)"
fi
chmod 755 device/vsmart/juniper/recovery/root/system/bin/* 2>/dev/null || true
log "device tree copied: $(find device/vsmart/juniper -type f | wc -l) files, prebuilt: $(ls device/vsmart/juniper/prebuilt 2>/dev/null | tr '\n' ' ')"

if [ ! -d device/qcom/twrp-common ] || [ -z "$(ls -A device/qcom/twrp-common 2>/dev/null)" ]; then
  log "WARN: device/qcom/twrp-common missing after sync; cloning TeamWin android_device_qcom_twrp-common branch android-12.1"
  mkdir -p device/qcom
  run_logged git clone --depth=1 -b android-12.1 https://github.com/TeamWin/android_device_qcom_twrp-common.git device/qcom/twrp-common \
    || log "WARN: twrp-common clone failed; qcom_decrypt packages may be missing (build may fail/verify may flag decrypt entries)"
else
  log "device/qcom/twrp-common present"
fi

# --------------------------------------------------------------------------- envsetup + lunch
CURRENT_STEP="lunch"
source_logged() {
  local f="$1" tmp rc
  tmp=$(mktemp)
  set +u
  source "$f" >"$tmp" 2>&1
  rc=$?
  set -u
  cat "$tmp" | tee -a "$BUILD_LOG"
  rm -f "$tmp"
  return $rc
}
# build/envsetup.sh and its functions (print_lunch_menu, lunch, mka) reference optional
# variables (TOP, ZSH_VERSION, TARGET_*) without defaulting; under `set -u` they abort
# the whole script with "unbound variable" and no message. Disable nounset around them.
source_logged build/envsetup.sh || die "source build/envsetup.sh failed"

set +u
menu_raw=$(print_lunch_menu 2>/dev/null || true)
set -u
menu_targets=$(printf '%s\n' "$menu_raw" | grep -oE 'twrp_juniper-[A-Za-z0-9._-]+' | sort -u || true)
log "lunch menu twrp_juniper entries: $(printf '%s' "${menu_targets:-<none>}" | tr '\n' ' ')"

lunch_target="${TWRP_LUNCH:-}"
if [ -z "$lunch_target" ]; then
  if [ -f device/vsmart/juniper/AndroidProducts.mk ]; then
    lunch_target=$(grep -E 'COMMON_LUNCH_CHOICES' device/vsmart/juniper/AndroidProducts.mk 2>/dev/null | grep -oE 'twrp_juniper-[A-Za-z0-9._-]+' | head -n1 || true)
    if [ -z "$lunch_target" ]; then
      pm=$(grep -E 'PRODUCT_MAKEFILES' device/vsmart/juniper/AndroidProducts.mk 2>/dev/null | grep -oE '[A-Za-z0-9_.-]+\.mk' | head -n1 || true)
      [ -n "$pm" ] && lunch_target="${pm%.mk}-eng"
    fi
  fi
  [ -n "$lunch_target" ] || lunch_target=$(printf '%s\n' "$menu_targets" | head -n1 || true)
  [ -n "$lunch_target" ] || lunch_target="twrp_juniper-eng"
fi

candidates=$(printf '%s\n' "$lunch_target" twrp_juniper-eng $menu_targets | awk 'NF && !seen[$0]++')
lunch_ok=0
TARGET_PRODUCT=""
for t in $candidates; do
  log "lunch $t"
  tmp=$(mktemp)
  set +u
  lunch "$t" >"$tmp" 2>&1
  lrc=$?
  set -u
  cat "$tmp" | tee -a "$BUILD_LOG"
  rm -f "$tmp"
  if [ "$lrc" -eq 0 ] && [ -n "${TARGET_PRODUCT:-}" ]; then
    lunch_ok=1
    break
  fi
  log "WARN: lunch $t failed (rc=$lrc, TARGET_PRODUCT=${TARGET_PRODUCT:-})"
done
[ "$lunch_ok" -eq 1 ] || die "could not lunch a twrp_juniper target (tried: $(echo $candidates))"
log "lunched: TARGET_PRODUCT=$TARGET_PRODUCT TARGET_DEVICE=${TARGET_DEVICE:-?} TARGET_BUILD_VARIANT=${TARGET_BUILD_VARIANT:-?} TARGET_ARCH=${TARGET_ARCH:-?}"

# --------------------------------------------------------------------------- relink guard helpers
# >>> relink-guard helpers >>>
# Extracted verbatim by agents_out/_r3_67_scratch/test_relink_guard.sh (awk between the two
# markers) and sourced there against a fake out/ tree; keep this block free of top-level side
# effects. Facts behind it (2026-12-21): an incremental `mka recoveryimage` after editing
# bootable/recovery/mtp/ffs/MtpDevHandle.cpp rebuilt out/.../system/lib64/libtwrpmtp-ffs.so
# (patched sha256 0ad30f17…) but left recovery/root/system/lib64/libtwrpmtp-ffs.so STALE
# (829d9aa9…) because the relink_libraries phony package (bootable/recovery/prebuilt/Android.mk
# -> prebuilt/relink.sh, which copies TARGET_OUT_SHARED_LIBRARIES/*.so into the recovery root)
# was not re-run. Deleting recovery/root/relink_libraries-timestamp and
# obj/FAKE/relink_libraries_intermediates/relink_libraries-timestamp (plus the stale
# recovery-root lib and recovery.img/ramdisk-recovery.img) and rebuilding fixed it.
RELINK_VERIFY_LIBS_DEFAULT="libtwrpmtp-ffs.so"

# relink_guard_verify_libs: print (one per line) the lib basenames whose recovery-root copy
# must be byte-identical to out/.../system/lib64/. libtwrpmtp-ffs.so is always checked;
# TWRP_RELINK_VERIFY_LIBS (space-separated basenames) can add more libs that relink.sh copies
# verbatim from TARGET_OUT_SHARED_LIBRARIES. Do NOT scan all of recovery/root/system/lib64/*.so:
# 27 of 155 .so files there are legitimate recovery variants that differ from system/lib64 by
# design (e.g. libion.recovery, libfs_mgr.so, libunwindstack.so, libprocessgroup*.so).
relink_guard_verify_libs() {
  local libs="$RELINK_VERIFY_LIBS_DEFAULT ${TWRP_RELINK_VERIFY_LIBS:-}" lib out=""
  for lib in $libs; do
    case " $out " in *" $lib "*) continue ;; esac
    out="$out $lib"
  done
  printf '%s\n' ${out# }
}

# relink_guard_preclean <out_dir> [lib...]: delete both relink_libraries-timestamp files
# (rm -f, absent is fine and logged) so the relink_libraries phony package re-runs, and delete
# a recovery-root copy of a verified lib only when it exists AND differs from its system/lib64
# counterpart (never delete when the system counterpart is missing — mka has not built it yet).
relink_guard_preclean() {
  local out_dir="$1" lib rec sys h_rec h_sys rc=0 ts
  shift
  for ts in "$out_dir/recovery/root/relink_libraries-timestamp" \
            "$out_dir/obj/FAKE/relink_libraries_intermediates/relink_libraries-timestamp"; do
    if [ -e "$ts" ]; then
      rm -f "$ts" && log "relink-guard: removed $ts"
    else
      log "relink-guard: absent (ok): $ts"
    fi
  done
  for lib in "$@"; do
    rec="$out_dir/recovery/root/system/lib64/$lib"
    sys="$out_dir/system/lib64/$lib"
    [ -e "$rec" ] || continue
    if [ ! -f "$sys" ]; then
      log "relink-guard: $lib exists only in recovery/root (no system/lib64 counterpart yet); leaving it for mka"
      continue
    fi
    if cmp -s "$rec" "$sys"; then
      log "relink-guard: $lib recovery-root copy already matches system/lib64 ($(sha256sum "$sys" | awk '{print $1}'))"
    else
      h_rec=$(sha256sum "$rec" | awk '{print $1}')
      h_sys=$(sha256sum "$sys" | awk '{print $1}')
      if rm -f "$rec"; then
        log "relink-guard: removed STALE $rec (recovery/root sha256=$h_rec != system/lib64 sha256=$h_sys)"
      else
        log "WARN: relink-guard: could not remove stale $rec"
        rc=1
      fi
    fi
  done
  return "$rc"
}

# relink_guard_check <out_dir> [lib...]: after mka, every verified lib must exist in both
# recovery/root/system/lib64 and system/lib64 with equal sha256. Logs OK lines; on mismatch
# logs both hashes (MISSING when absent) and returns 1.
relink_guard_check() {
  local out_dir="$1" rc=0 lib rec sys h_rec h_sys
  shift
  for lib in "$@"; do
    rec="$out_dir/recovery/root/system/lib64/$lib"
    sys="$out_dir/system/lib64/$lib"
    if [ -f "$rec" ]; then h_rec=$(sha256sum "$rec" | awk '{print $1}'); else h_rec="MISSING"; fi
    if [ -f "$sys" ]; then h_sys=$(sha256sum "$sys" | awk '{print $1}'); else h_sys="MISSING"; fi
    if [ "$h_rec" != "MISSING" ] && [ "$h_rec" = "$h_sys" ]; then
      log "relink-guard: OK $lib recovery/root == system/lib64 ($h_rec)"
    else
      log "relink-guard: MISMATCH $lib recovery/root=$h_rec system/lib64=$h_sys"
      rc=1
    fi
  done
  return "$rc"
}

# relink_guard_recovery_cmd <out_dir> [lib...]: the exact manual recovery command (also the
# known-good sequence from the 2026-12-21 fix) to print when the auto-retry did not help.
relink_guard_recovery_cmd() {
  local out_dir="$1" lib
  shift
  printf 'cd %s && rm -f recovery/root/relink_libraries-timestamp obj/FAKE/relink_libraries_intermediates/relink_libraries-timestamp recovery.img ramdisk-recovery.img' "$out_dir"
  for lib in "$@"; do printf ' recovery/root/system/lib64/%s' "$lib"; done
  printf ' && mka -j%s recoveryimage\n' "${JOBS:-12}"
}

# relink_guard_build_recoveryimage <out_dir> <mka-runner-fn> [lib...]: preclean -> runner ->
# check; on mismatch preclean again, remove the already-built recovery.img and
# ramdisk-recovery.img so the ramdisk is repacked, re-run the runner ONCE (bounded), re-check.
# Returns 0 when the recovery-root libs match (or after a successful auto-retry), non-zero when
# they are still stale after the single retry (the runner itself calls die on mka failure).
relink_guard_build_recoveryimage() {
  local out_dir="$1" runner="$2" libs=() lib
  shift 2
  for lib in "$@"; do libs+=("$lib"); done
  relink_guard_preclean "$out_dir" "${libs[@]}" || return 1
  "$runner" || return 1
  if relink_guard_check "$out_dir" "${libs[@]}"; then
    log "relink-guard: recovery-ramdisk libs match system/lib64"
    return 0
  fi
  log "relink-guard: recovery-ramdisk lib MISMATCH after mka; auto-retry once (relink timestamps + stale libs + recovery.img/ramdisk-recovery.img, rebuild)"
  relink_guard_preclean "$out_dir" "${libs[@]}" || return 1
  rm -f "$out_dir/recovery.img" "$out_dir/ramdisk-recovery.img"
  log "relink-guard: removed $out_dir/recovery.img and $out_dir/ramdisk-recovery.img for a clean relink"
  "$runner" || return 1
  if relink_guard_check "$out_dir" "${libs[@]}"; then
    log "relink-guard: recovery-ramdisk libs match system/lib64 after auto-retry"
    return 0
  fi
  log "relink-guard: recovery-ramdisk libs STILL STALE after one auto-retry"
  log "relink-guard: manual recovery command: $(relink_guard_recovery_cmd "$out_dir" "${libs[@]}")"
  return 1
}
# <<< relink-guard helpers <<<

# --------------------------------------------------------------------------- build
CURRENT_STEP="build"
JOBS="${TWRP_JOBS:-}"
if [ -z "$JOBS" ]; then
  nproc_n=$(nproc)
  if [ "$nproc_n" -gt 12 ]; then JOBS=12; else JOBS="$nproc_n"; fi
  log "TWRP_JOBS unset: using -j$JOBS (nproc=$nproc_n, capped at 12 per plan §4 for WSL2 default ~50% RAM)"
fi
export ALLOW_MISSING_DEPENDENCIES=true

OUT_DIR="$WORKDIR/out/target/product/juniper"
RECOVERY_IMG="$OUT_DIR/recovery.img"
RAMDISK_IMG="$OUT_DIR/ramdisk-recovery.img"

MKA_RC=0
run_mka_recoveryimage() {
  log "starting: mka -j$JOBS recoveryimage (log: $BUILD_LOG)"
  set +u
  mka -j"$JOBS" recoveryimage 2>&1 | tee -a "$BUILD_LOG"
  MKA_RC=${PIPESTATUS[0]}
  set -u
  [ "$MKA_RC" -eq 0 ] || die "mka recoveryimage failed rc=$MKA_RC"
  return 0
}

# R3-67 guard: preclean relink timestamps + stale recovery-root lib -> mka -> assert that every
# verified recovery/root/system/lib64 lib has the same sha256 as its system/lib64 counterpart;
# on mismatch auto-retry ONCE (timestamps + stale libs + recovery.img/ramdisk-recovery.img) and
# then die with both hashes + the exact manual recovery command. See relink-guard helpers above.
mapfile -t RELINK_LIBS < <(relink_guard_verify_libs)
log "relink-guard: recovery/root vs system/lib64 sha256 check for: ${RELINK_LIBS[*]}"
if ! relink_guard_build_recoveryimage "$OUT_DIR" run_mka_recoveryimage "${RELINK_LIBS[@]}"; then
  die "recovery-ramdisk libs failed the relink guard after one auto-retry; run the manual recovery command logged above and rebuild"
fi

[ -f "$RECOVERY_IMG" ] || die "build finished but $RECOVERY_IMG not found"
log "build output: $RECOVERY_IMG ($(stat -c %s "$RECOVERY_IMG") bytes, sha256 $(sha256sum "$RECOVERY_IMG" | awk '{print $1}'))"
[ -f "$RAMDISK_IMG" ] && log "ramdisk-recovery.img: $(stat -c %s "$RAMDISK_IMG") bytes sha256 $(sha256sum "$RAMDISK_IMG" | awk '{print $1}')"

# --------------------------------------------------------------------------- verify / repack
CURRENT_STEP="verify-built-image"
verify_image() {
  local img="$1" out rc
  if [ ! -f "$VERIFY_PY" ]; then
    log "WARN: verifier $VERIFY_PY not found; skipping in-WSL gate (Windows orchestrator will verify)"
    return 0
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    log "WARN: python3 not found; skipping in-WSL gate"
    return 0
  fi
  out=$(python3 "$VERIFY_PY" "$img" --refs "$REFS_DIR" --devicetree "$WORKDIR/device/vsmart/juniper" 2>&1)
  rc=$?
  printf '%s\n' "$out" | tee -a "$BUILD_LOG"
  return $rc
}

# R3-67: raw `mka recoveryimage` output (out/.../recovery.img) is NOT expected to pass the
# offline gate. AOSP 12.1's mkbootimg writes build-time header defaults that differ from the
# stock recovery header the gate checks against (refs/_stock_recovery_head.bin):
#   * os_version 16.1.0 / os_patch_level 2099-12-31 (0x2004063c) instead of stock 10.0.0 / 2020-12
#   * cmdline with a duplicated "buildvariant=user buildvariant=eng" instead of the stock cmdline
#   * second_addr 0 instead of base + second_offset (0x00f00000)
# So the else branch below is the normal final-image path, not an error fallback: it repacks
# the same ramdisk-recovery.img with system/tools/mkbootimg/mkbootimg.py using the stock
# cmdline/os_version/os_patch_level, the concatenated prebuilt dtb + recovery_dtbo, and patches
# the 32-bit second_addr field at header offset 28 to 0x00f00000 (which yields PASS 48/48).
# Keep this branch intact.
if verify_image "$RECOVERY_IMG"; then
  FINAL_IMAGE_LOCAL="$RECOVERY_IMG"
  log "build-system recovery.img passes the offline verification gate"
else
  log "WARN: build-system recovery.img failed the offline gate; doing deterministic manual repack (plan §3) with mkbootimg.py"
  MKBOOTIMG="$WORKDIR/system/tools/mkbootimg/mkbootimg.py"
  [ -f "$MKBOOTIMG" ] || die "mkbootimg.py not found at $MKBOOTIMG; cannot repack"
  [ -f "$RAMDISK_IMG" ] || die "ramdisk-recovery.img not found at $RAMDISK_IMG; cannot repack"
  DTB_IMG="$OUT_DIR/dtb-repack.img"
  if ls device/vsmart/juniper/prebuilt/dtb/*.dtb >/dev/null 2>&1; then
    log "building deterministic dtb image from device/vsmart/juniper/prebuilt/dtb/*.dtb"
    cat device/vsmart/juniper/prebuilt/dtb/*.dtb > "$DTB_IMG" || die "failed to create $DTB_IMG"
  elif [ -f "$OUT_DIR/dtb.img" ]; then
    DTB_IMG="$OUT_DIR/dtb.img"
  else
    die "no dtb source: neither device/vsmart/juniper/prebuilt/dtb/*.dtb nor $OUT_DIR/dtb.img"
  fi
  REPACKED="$OUT_DIR/twrp-3.7.1_12-juniper.img"
  REPACK_CMDLINE="console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user"
  run_logged python3 "$MKBOOTIMG" \
    --kernel device/vsmart/juniper/prebuilt/Image.gz \
    --ramdisk "$RAMDISK_IMG" \
    --cmdline "$REPACK_CMDLINE" \
    --base 0x00000000 --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 \
    --second_offset 0x00f00000 --tags_offset 0x00000100 --pagesize 4096 \
    --header_version 2 --os_version 10.0.0 --os_patch_level 2020-12 \
    --dtb "$DTB_IMG" --dtb_offset 0x01f00000 \
    --recovery_dtbo device/vsmart/juniper/prebuilt/dtbo.img \
    --output "$REPACKED" || die "mkbootimg.py repack failed"
  # Stock-header parity: the stock recovery header (refs/_stock_recovery_head.bin) has
  # second_size=0 AND second_addr=0x00f00000 (Android 10's C mkbootimg wrote base+second_offset
  # unconditionally). AOSP 12.1 mkbootimg.py writes second_load_address=0 when --second is absent
  # (system/tools/mkbootimg/mkbootimg.py: second_load_address = (base + second_offset)
  # if filesize(second) > 0 else 0), so the gate's "second_addr == base + second_offset" check
  # fails. Patch the 32-bit LE second_addr field at header offset 28 to the stock value; it is a
  # load-address field only (not part of the header id hash) and second_size stays 0, so the
  # bootloader does not load a second stage.
  python3 -c '
import struct, sys
p = sys.argv[1]
b = bytearray(open(p, "rb").read(4096))
assert bytes(b[:8]) == b"ANDROID!", bytes(b[:8])
second_size, second_addr = struct.unpack_from("<II", b, 24)
if second_size == 0 and second_addr == 0:
    struct.pack_into("<I", b, 28, 0x00F00000)
    with open(p, "r+b") as f:
        f.write(b)
    print("second_addr: patched 0x0 -> 0xf00000 (stock parity)")
else:
    print("second_addr: left unchanged 0x%x (second_size=%d)" % (second_addr, second_size))
' "$REPACKED" | tee -a "$BUILD_LOG" || die "second_addr stock-parity patch failed"
  verify_image "$REPACKED" || die "repacked image also failed the offline verification gate"
  FINAL_IMAGE_LOCAL="$REPACKED"
  log "repacked image passes the offline verification gate"
fi

# --------------------------------------------------------------------------- expose final image for Windows
CURRENT_STEP="finalize"
FINAL_IMAGE_WINDOWS="$(to_windows_path "$FINAL_IMAGE_LOCAL")"
if [ -z "$FINAL_IMAGE_WINDOWS" ]; then
  COPY_TARGET="$LOG_DIR/twrp-3.7.1_12-juniper.img"
  log "final image is not on /mnt/e; copying to $COPY_TARGET for Windows-side verification"
  cp -f "$FINAL_IMAGE_LOCAL" "$COPY_TARGET" || die "failed to copy final image to $COPY_TARGET"
  FINAL_IMAGE_LOCAL="$COPY_TARGET"
  FINAL_IMAGE_WINDOWS="$(to_windows_path "$COPY_TARGET")"
fi
log "FINAL_IMAGE_LOCAL=$FINAL_IMAGE_LOCAL"
log "FINAL_IMAGE_WINDOWS=$FINAL_IMAGE_WINDOWS"
log "final image sha256: $(sha256sum "$FINAL_IMAGE_LOCAL" | awk '{print $1}')"
CURRENT_STEP="done"
exit 0
