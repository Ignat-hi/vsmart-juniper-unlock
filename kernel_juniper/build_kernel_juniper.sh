#!/usr/bin/env bash
# build_kernel_juniper.sh — build the Vsmart Joy 4 (juniper, SM6125) arm64 kernel
# Image.gz from MiCode/Xiaomi_Kernel_OpenSource (ginkgo-q-oss, Linux 4.14.117)
# plus this kit's juniper_defconfig.
#
# Run inside WSL2 Debian as root (source tree, toolchain and output live on ext4):
#   wsl.exe -d Debian -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/kernel_juniper/build_kernel_juniper.sh
#
# Environment overrides:
#   SRC       kernel source tree. Default: /root/k35/src if it exists, otherwise
#             /root/kernel_juniper/src (fresh `git clone --depth 1 -b ginkgo-q-oss`
#             of MiCode/Xiaomi_Kernel_OpenSource, checked out at PINNED_COMMIT).
#   OUT       build output dir (default: /root/kernel_juniper/out)
#   JOBS      make -j value (default: nproc)
#   TARGET    make target(s) (default: all; e.g. TARGET="Image.gz", TARGET=dtbs)
#   CLANG_BIN / GCC_BIN  toolchain bin dirs (defaults: TWRP prebuilts, see below)
#   KERNEL_REPO / KERNEL_BRANCH / PINNED_COMMIT  source pin (defaults: MiCode
#             ginkgo-q-oss @ 82e7d59525bd170160d671ea76c5f8721208d857)
#
# Reproducibility (optional, standard kbuild pass-through env):
#   KBUILD_BUILD_VERSION, KBUILD_BUILD_TIMESTAMP, KBUILD_BUILD_USER, KBUILD_BUILD_HOST
#   and the module-signing key at $OUT/certs/signing_key.pem (CONFIG_MODULE_SIG=y
#   embeds its certificate into vmlinux). See README.md.
#
# No apt installs, no source-tree edits: the tree is only built out-of-tree (O=$OUT).
set -euo pipefail

START_EPOCH=$(date +%s)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFCONFIG="$SCRIPT_DIR/arch/arm64/configs/juniper_defconfig"

# Upstream head of MiCode/Xiaomi_Kernel_OpenSource branch ginkgo-q-oss, verified with
# `git ls-remote` and the /root/k35/src clone on 2026-12-21. NOTE: R3-02/R3-35/R3-37
# and the task brief print this as 82e7d59525bd160170... (nibbles 16/17 swapped, a typo;
# that object does not exist upstream).
PINNED_COMMIT="${PINNED_COMMIT:-82e7d59525bd170160d671ea76c5f8721208d857}"
KERNEL_REPO="${KERNEL_REPO:-https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git}"
KERNEL_BRANCH="${KERNEL_BRANCH:-ginkgo-q-oss}"

# Toolchain proven in R3-35/R3-37: pre-existing TWRP prebuilts in WSL, nothing installed.
CLANG_DIR="${CLANG_BIN:-/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin}"
GCC_DIR="${GCC_BIN:-/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin}"

# Exact flags from R3-35: clang 12.0.5 (r416183b) + GNU binutils 4.9; -fcommon is
# required for the in-tree host dtc when building with host gcc >= 10 (gcc 16 here).
HOSTCFLAGS_FIXED="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"

if [ -z "${SRC:-}" ]; then
  if [ -d /root/k35/src ]; then SRC=/root/k35/src; else SRC=/root/kernel_juniper/src; fi
fi
OUT="${OUT:-/root/kernel_juniper/out}"
if [ -z "${JOBS:-}" ]; then JOBS="$(nproc 2>/dev/null || echo 4)"; fi
TARGET="${TARGET:-all}"

die() { echo "ERROR: $*" >&2; exit 1; }
log() { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }

report_file() {
  local label="$1" path="$2" sz sha
  if [ -f "$path" ]; then
    sz=$(stat -c %s "$path")
    sha=$(sha256sum "$path" | awk '{print $1}')
    printf '%-11s : %s  (%s bytes, sha256 %s)\n' "$label" "$path" "$sz" "$sha"
  else
    printf '%-11s : %s  (MISSING)\n' "$label" "$path"
  fi
}

summary() {
  local rc=$?
  trap - EXIT
  set +e
  local end_epoch elapsed n_ko n_dtb
  end_epoch=$(date +%s)
  elapsed=$((end_epoch - START_EPOCH))
  echo
  echo "==================== JUNIPER KERNEL BUILD SUMMARY ===================="
  echo "exit_status  : $rc"
  echo "elapsed      : ${elapsed}s"
  echo "src          : ${SRC:-?} @ $(git -C "${SRC:-/nonexistent}" rev-parse HEAD 2>/dev/null || echo '?')"
  echo "out          : ${OUT:-?}"
  echo "target       : ${TARGET:-?} (jobs=${JOBS:-?})"
  echo "config       : ${OUT:-?}/.config sha256=$(sha256sum "${OUT:-/nonexistent}/.config" 2>/dev/null | awk '{print $1}')"
  if [ -f "${OUT:-/nonexistent}/include/config/kernel.release" ]; then
    echo "kernelrelease: $(cat "${OUT:-/nonexistent}/include/config/kernel.release")"
  fi
  if [ -n "${OUT:-}" ]; then
    report_file "Image.gz" "$OUT/arch/arm64/boot/Image.gz"
    report_file "Image"    "$OUT/arch/arm64/boot/Image"
    report_file "vmlinux"  "$OUT/vmlinux"
    n_ko=$(find "$OUT" -type f -name '*.ko' 2>/dev/null | wc -l | tr -d ' ')
    n_dtb=$(find "$OUT" -type f -name '*.dtb' 2>/dev/null | wc -l | tr -d ' ')
    echo "modules      : $n_ko .ko"
    echo "dtbs         : $n_dtb .dtb"
  fi
  echo "======================================================================"
  exit "$rc"
}
trap summary EXIT

# ---- inputs ------------------------------------------------------------------
[ -f "$DEFCONFIG" ] || die "defconfig not found: $DEFCONFIG"

missing=0
for f in \
  "$CLANG_DIR/clang" \
  "$GCC_DIR/aarch64-linux-android-gcc" \
  "$GCC_DIR/aarch64-linux-android-elfedit" \
  "$GCC_DIR/aarch64-linux-android-ar" \
  "$GCC_DIR/aarch64-linux-android-as" \
  "$GCC_DIR/aarch64-linux-android-ld" \
  "$GCC_DIR/aarch64-linux-android-nm" \
  "$GCC_DIR/aarch64-linux-android-objcopy" \
  "$GCC_DIR/aarch64-linux-android-objdump" \
  "$GCC_DIR/aarch64-linux-android-readelf" \
  "$GCC_DIR/aarch64-linux-android-strip"; do
  if [ ! -x "$f" ]; then
    echo "ERROR: toolchain component missing or not executable: $f" >&2
    missing=1
  fi
done
if [ "$missing" -ne 0 ]; then
  die "prebuilt toolchain not found (need clang-r416183b + aarch64-linux-android-4.9 under /root/twrp/prebuilts; override with CLANG_BIN/GCC_BIN). See README.md."
fi
for t in gcc make bc flex bison perl python3 openssl git; do
  command -v "$t" >/dev/null 2>&1 || die "required host tool not found on PATH: $t"
done

# ---- source tree: acquire if needed, then verify the pinned commit -----------
CLONED=0
if [ ! -d "$SRC/.git" ]; then
  if [ -e "$SRC" ] && [ -n "$(ls -A "$SRC" 2>/dev/null)" ]; then
    die "SRC=$SRC exists but is not a git clone; refusing to touch it"
  fi
  log "cloning $KERNEL_REPO (branch $KERNEL_BRANCH, depth 1) -> $SRC"
  mkdir -p "$(dirname "$SRC")"
  git clone --depth 1 --single-branch -b "$KERNEL_BRANCH" "$KERNEL_REPO" "$SRC"
  CLONED=1
fi
HEAD="$(git -C "$SRC" rev-parse HEAD)"
if [ "$HEAD" != "$PINNED_COMMIT" ] && [ "$CLONED" = 1 ]; then
  log "checking out pinned commit $PINNED_COMMIT"
  if ! git -C "$SRC" checkout -q "$PINNED_COMMIT" 2>/dev/null; then
    git -C "$SRC" fetch -q --depth 1 origin "$PINNED_COMMIT"
    git -C "$SRC" checkout -q FETCH_HEAD
  fi
  HEAD="$(git -C "$SRC" rev-parse HEAD)"
fi
if [ "$HEAD" != "$PINNED_COMMIT" ]; then
  die "SRC=$SRC is at commit $HEAD, expected pinned ginkgo-q-oss commit $PINNED_COMMIT (check it out or point SRC at a matching clone)"
fi
log "source: $SRC @ $HEAD (pinned commit OK)"

# ---- toolchain environment ---------------------------------------------------
export PATH="$CLANG_DIR:$GCC_DIR:$PATH"
export ARCH=arm64
export SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="$HOSTCFLAGS_FIXED"
export LC_ALL=C
export LANG=C

log "clang: $("$CLANG_DIR/clang" --version 2>&1 | head -n1)"
log "gcc:   $("$GCC_DIR/aarch64-linux-android-gcc" --version 2>&1 | head -n1)"
log "host:  $(gcc --version 2>&1 | head -n1); $(make --version 2>&1 | head -n1)"
log "out:   $OUT | jobs=$JOBS | target=$TARGET"

# ---- configure ---------------------------------------------------------------
mkdir -p "$OUT"
cp -f "$DEFCONFIG" "$OUT/.config"
log "seeded $OUT/.config from $DEFCONFIG (sha256 $(sha256sum "$OUT/.config" | awk '{print $1}'))"

log "make olddefconfig"
make -C "$SRC" O="$OUT" ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" \
     CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" olddefconfig
log "olddefconfig done; resolved $OUT/.config sha256 $(sha256sum "$OUT/.config" | awk '{print $1}')"

# ---- build -------------------------------------------------------------------
log "build: make -C $SRC -j$JOBS O=$OUT ARCH=arm64 CC=$CC CLANG_TRIPLE=$CLANG_TRIPLE CROSS_COMPILE=$CROSS_COMPILE HOSTCFLAGS=\"$HOSTCFLAGS\" $TARGET"
make -C "$SRC" -j"$JOBS" O="$OUT" ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" \
     CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" $TARGET
log "make exited 0"
