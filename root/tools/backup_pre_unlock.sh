#!/usr/bin/env bash
# backup_pre_unlock.sh - Pre-bootloader-unlock / pre-TWRP backup for Vsmart Joy 4 (juniper).
#
# Uses the temporary root daemon (/data/local/tmp/juniper_root) to read block devices
# read-only and stream them to the host. Target device serial defaults to BKG00129482.
# Output defaults to <vsmart>/refs/backup/ (override with BACKUP_DIR=...).
#
# Partition names and sizes are taken from:
#   device_tree_extracted/SUMMARY.md
#   device_tree_extracted/partitions/by_name_sizes.txt  (sectors * 512 bytes)
#
# Method:
#   * Device-side sha256 of the raw bytes is computed through the temporary root.
#   * Raw bytes are streamed through `adb exec-out` (binary-safe, no PTY conversion).
#   * Host sha256 of the pulled raw file must equal the device sha256.
#   * Files >= 16 MiB are gzip-compressed; the gzip is decompressed back and compared
#     to the device sha256 before it is accepted.
#   * SHA256SUMS.txt records the sha256 of every stored artifact (the .gz file itself
#     for compressed artifacts). Re-runs skip an artifact only when the file exists AND
#     its current sha256 matches the hash recorded in SHA256SUMS.txt.
#
# Notes:
#   * `fastboot getvar all` is intentionally NOT captured here. That requires rebooting
#     into the bootloader/fastboot and this script is deliberately read-only via temp root.
#   * `lpdump` is attempted and saved (best effort). On this Android 10 build it is known
#     to fail with "Cannot get lpdump service", so the first 4 MiB of super (which contains
#     the LP geometry + primary/backup metadata and the start of the first extent) is saved
#     as super_head_4MiB.bin. Full 4.5 GiB super is opt-in (--with-super).
#   * userdata is not backed up here (64 GiB, FBE-encrypted; unlock may wipe it - copy your
#     personal data through Android/TWRP separately).

set -u -o pipefail

export MSYS_NO_PATHCONV=1

ADB="${ADB:-/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe}"
SERIAL="${ANDROID_SERIAL:-BKG00129482}"
export ANDROID_SERIAL="$SERIAL"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DEFAULT_BACKUP_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)/refs/backup"
BACKUP_DIR="${BACKUP_DIR:-$DEFAULT_BACKUP_DIR}"
SUMS_FILE="$BACKUP_DIR/SHA256SUMS.txt"

GZIP_THRESHOLD_BYTES=$((16 * 1024 * 1024))
GZIP_LEVEL=6
SUPER_HEAD_BYTES=$((4 * 1024 * 1024))
EMPTY_SHA256="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

# Per-command timeouts (seconds). Timeouts for byte-sized operations scale with size so
# every adb/root read, hash, and compression step is bounded even for 4.5 GiB super.
ADB_STATE_TIMEOUT=20
ROOT_TEST_TIMEOUT=30
TEXT_DUMP_TIMEOUT=30
R_TIMEOUT=120

TRANSFER_BASE_TIMEOUT=120
TRANSFER_MIN_MIBPS=4

DEVICE_HASH_BASE_TIMEOUT=90
DEVICE_HASH_MIN_MIBPS=8

HOST_HASH_BASE_TIMEOUT=30
HOST_HASH_MIN_MIBPS=32

GZIP_BASE_TIMEOUT=120
GZIP_MIN_MIBPS=8

GUNZIP_VERIFY_BASE_TIMEOUT=120
GUNZIP_VERIFY_MIN_MIBPS=16

# Default partition set: name:expected_bytes
# Sizes verified against SUMMARY.md / by_name_sizes.txt:
#   recovery      sda11  196608 sectors = 100663296 (96 MiB)
#   boot          sde19  131072 sectors =  67108864 (64 MiB)
#   dtbo          sde16   49152 sectors =  25165824 (24 MiB)
#   vbmeta        sde15     128 sectors =     65536 (64 KiB)
#   vbmeta_system sda13     128 sectors =     65536 (64 KiB)
#   misc          sda3     2048 sectors =   1048576 (1 MiB)
#   persist       sda2    65536 sectors =  33554432 (32 MiB)
#   metadata      sda16   32768 sectors =  16777216 (16 MiB)
#   modemst1      sdf2     4096 sectors =   2097152 (2 MiB)
#   modemst2      sdf3     4096 sectors =   2097152 (2 MiB)
#   fsg           sdf5    20480 sectors =  10485760 (10 MiB)
#   fsc           sdf4      256 sectors =    131072 (128 KiB)
#   oeminfo       sda10    2048 sectors =   1048576 (1 MiB)
#   frp           sda5     1024 sectors =    524288 (512 KiB)
#   devinfo       sde39       8 sectors =      4096 (4 KiB)
DEFAULT_PARTITIONS=(
  "recovery:100663296"
  "boot:67108864"
  "dtbo:25165824"
  "vbmeta:65536"
  "vbmeta_system:65536"
  "misc:1048576"
  "persist:33554432"
  "metadata:16777216"
  "modemst1:2097152"
  "modemst2:2097152"
  "fsg:10485760"
  "fsc:131072"
  "oeminfo:1048576"
  "frp:524288"
  "devinfo:4096"
)

# Optional partitions (flags):
#   splash sde43  66848 sectors =  34226176 (~32.6 MiB)
#   modem  sde4  409600 sectors = 209715200 (200 MiB)
#   super  sda14 9437184 sectors = 4831838208 (4.5 GiB)
SPLASH_BYTES=34226176
MODEM_BYTES=209715200
SUPER_BYTES=4831838208

WITH_SUPER=0
WITH_SPLASH=0
WITH_MODEM=0
DRY_RUN=0
VERIFY_MODE=0

TMP_DIR=""
REASON=""
FETCHED_SHA256=""
FAILURES=0
FAILED_ITEMS=()
declare -A MANIFEST=()

usage() {
  cat <<EOF
Usage: $(basename -- "$0") [OPTIONS]

Back up pre-bootloader-unlock partitions and device state from Vsmart Joy 4
(juniper, serial BKG00129482) over the temporary root daemon, into:
  <vsmart>/refs/backup/   (override with BACKUP_DIR=...)

Options:
  --with-super   Also back up the full 4.5 GiB super partition (default: skip;
                 lpdump + first 4 MiB of super are always saved as metadata)
  --with-splash  Also back up splash (~32.6 MiB)
  --with-modem   Also back up modem (200 MiB)
  --verify       Re-check every file listed in backup/SHA256SUMS.txt (no adb)
  --dry-run      Print what would be copied without touching the phone or writing
  -h, --help     Show this help

Environment:
  ADB            adb binary (default: /c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe)
  ANDROID_SERIAL adb serial (default: BKG00129482)
  BACKUP_DIR     host output directory (default: <vsmart>/refs/backup)

Default artifacts:
  Text: getprop.txt, proc_cmdline.txt, proc_partitions.txt, ls_by_name.txt,
        by_name_map.txt, proc_iomem.txt, lpdump.txt
  Super metadata: super_head_4MiB.bin (first 4 MiB of /dev/block/by-name/super)
  Partitions: recovery, boot, dtbo, vbmeta, vbmeta_system, misc, persist,
              metadata, modemst1, modemst2, fsg, fsc, oeminfo, frp, devinfo

All adb/root transfer, hashing and compression commands are bounded by timeout.
Artifacts >= 16 MiB are gzip-compressed. Re-runs are idempotent: an artifact is
skipped only if its on-disk sha256 matches SHA256SUMS.txt. Exit status is nonzero
if any item fails.
EOF
}

fail() { printf '[fail] %s\n' "$*" >&2; }
warn() { printf '[warn] %s\n' "$*" >&2; }

record_failure() {
  FAILURES=$((FAILURES + 1))
  FAILED_ITEMS+=("$1")
}

fmt_size() {
  local b="$1"
  if (( b >= 1073741824 )); then
    printf '%d.%02d GiB' $(( b / 1073741824 )) $(( (b % 1073741824) * 100 / 1073741824 ))
  elif (( b >= 1048576 )); then
    printf '%d.%02d MiB' $(( b / 1048576 )) $(( (b % 1048576) * 100 / 1048576 ))
  elif (( b >= 1024 )); then
    printf '%d.%02d KiB' $(( b / 1024 )) $(( (b % 1024) * 100 / 1024 ))
  else
    printf '%d B' "$b"
  fi
}

# calc_timeout <bytes> <base_seconds> <minimum_MiB_per_second>
calc_timeout() {
  local bytes="$1" base="$2" mibps="$3"
  local extra=$(( bytes / (mibps * 1048576) ))
  printf '%d' $(( base + extra ))
}

cleanup_tmp() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}

# Root command wrapper. Every invocation is bounded by GNU timeout.
# $1 = remote shell command (must not contain single quotes; it is single-quoted for su -c)
# $2 = optional timeout seconds (default R_TIMEOUT)
R() {
  local t="${2:-${R_TIMEOUT:-120}}"
  timeout -k 10 "${t}s" "$ADB" shell "/data/local/tmp/juniper_root su -c '$1'" </dev/null
}

# Binary-safe variant for streaming raw image bytes via `adb exec-out`.
# Caller redirects stdout to a file; never pipe binary output through tr.
R_EXEC_OUT() {
  local cmd="$1" t="$2"
  timeout -k 10 "${t}s" "$ADB" exec-out "/data/local/tmp/juniper_root su -c '$cmd'" </dev/null
}

# Host-side sha256 of a file; prints only the lowercase 64-hex hash.
host_sha256() {
  local file="$1" t="$2" out hash
  out=$(timeout -k 5 "${t}s" sha256sum -- "$file" 2>/dev/null) || return 1
  hash="${out%% *}"
  hash="${hash//$'\r'/}"
  hash="${hash,,}"
  [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s\n' "$hash"
}

# Run a root pipeline that ends in sha256sum and extract the digest.
root_sha256_from_cmd() {
  local cmd="$1" t="$2" out hash
  out=$(R "$cmd" "$t" 2>/dev/null | tr -d '\r') || return 1
  hash=$(printf '%s\n' "$out" | awk 'NF >= 1 { h=$1 } END { print h }')
  hash="${hash//$'\r'/}"
  hash="${hash,,}"
  [[ "$hash" =~ ^[0-9a-f]{64}$ ]] || return 1
  [[ "$hash" != "$EMPTY_SHA256" ]] || return 1
  printf '%s\n' "$hash"
}

existing_size() {
  local path="$1" sz
  [[ -f "$path" ]] || { printf '0'; return; }
  sz=$(stat -c %s -- "$path" 2>/dev/null) || sz=0
  [[ "$sz" =~ ^[0-9]+$ ]] || sz=0
  printf '%s' "$sz"
}

check_host_tools() {
  local missing=0 t
  for t in timeout tr awk sha256sum gzip stat mktemp df sort mv rm mkdir sed; do
    if ! command -v "$t" >/dev/null 2>&1; then
      fail "required host tool not found on PATH: $t"
      missing=1
    fi
  done
  return "$missing"
}

check_free_space() {
  local need="$1" label="$2" avail_kb avail_b
  if ! avail_kb=$(df -Pk "$BACKUP_DIR" 2>/dev/null | awk 'NR == 2 { print $4 }'); then
    warn "$label: could not determine free space in $BACKUP_DIR; continuing"
    return 0
  fi
  avail_kb="${avail_kb//$'\r'/}"
  if [[ ! "$avail_kb" =~ ^[0-9]+$ ]]; then
    warn "$label: could not parse free space for $BACKUP_DIR ('$avail_kb'); continuing"
    return 0
  fi
  avail_b=$(( avail_kb * 1024 ))
  if (( avail_b < need )); then
    fail "$label: not enough host disk space in $BACKUP_DIR: need $(fmt_size "$need"), available $(fmt_size "$avail_b")"
    return 1
  fi
  return 0
}

load_manifest() {
  local line hash rel
  MANIFEST=()
  [[ -f "$SUMS_FILE" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" =~ ^([0-9a-fA-F]{64})[[:space:]]+\*?(.+)$ ]]; then
      hash="${BASH_REMATCH[1],,}"
      rel="${BASH_REMATCH[2]}"
      MANIFEST["$rel"]="$hash"
    else
      warn "ignoring malformed line in $SUMS_FILE: $line"
    fi
  done < "$SUMS_FILE"
  return 0
}

write_manifest() {
  local tmp="$BACKUP_DIR/.SHA256SUMS.txt.tmp.$$" k
  {
    if (( ${#MANIFEST[@]} > 0 )); then
      for k in "${!MANIFEST[@]}"; do
        printf '%s  %s\n' "${MANIFEST[$k]}" "$k" || exit 1
      done | LC_ALL=C sort -k2,2
    fi
  } > "$tmp" || { rm -f -- "$tmp"; return 1; }
  mv -f -- "$tmp" "$SUMS_FILE" || { rm -f -- "$tmp"; return 1; }
  return 0
}

manifest_set() {
  local rel="$1" hash="$2"
  MANIFEST["$rel"]="$hash"
  write_manifest
}

# Returns 0 only when the file exists AND its current sha256 equals the recorded value
# (in --dry-run mode, existing file + manifest entry is enough; no hashing is done).
# Sets REASON for the caller on failure (and explains skip on success).
artifact_is_current() {
  local rel="$1"
  local path="$BACKUP_DIR/$rel" rec size t actual
  if [[ ! -f "$path" ]]; then
    REASON="absent"
    return 1
  fi
  rec="${MANIFEST[$rel]:-}"
  if [[ -z "$rec" ]]; then
    REASON="present but not recorded in SHA256SUMS.txt"
    return 1
  fi
  if (( DRY_RUN )); then
    REASON="present with manifest record (not re-hashed in dry-run)"
    return 0
  fi
  size=$(stat -c %s -- "$path" 2>/dev/null) || { REASON="cannot stat existing file"; return 1; }
  t=$(calc_timeout "$size" "$HOST_HASH_BASE_TIMEOUT" "$HOST_HASH_MIN_MIBPS")
  if ! actual=$(host_sha256 "$path" "$t"); then
    REASON="cannot compute sha256 of existing file"
    return 1
  fi
  if [[ "$actual" == "$rec" ]]; then
    REASON="sha256 matches SHA256SUMS.txt"
    return 0
  fi
  REASON="existing file sha256 differs from SHA256SUMS.txt"
  return 1
}

# Compute hash, move temp file into BACKUP_DIR, update SHA256SUMS.txt atomically.
# $3 = optional precomputed sha256 of $2.
commit_artifact() {
  local rel="$1" tmp="$2" known_hash="${3:-}" size hash t
  if [[ ! -f "$tmp" ]]; then
    fail "$rel: temporary artifact missing"
    return 1
  fi
  size=$(stat -c %s -- "$tmp" 2>/dev/null) || { fail "$rel: cannot stat temporary artifact"; return 1; }
  if [[ -n "$known_hash" ]]; then
    hash="$known_hash"
  else
    t=$(calc_timeout "$size" "$HOST_HASH_BASE_TIMEOUT" "$HOST_HASH_MIN_MIBPS")
    if ! hash=$(host_sha256 "$tmp" "$t"); then
      fail "$rel: host sha256 failed or timed out"
      return 1
    fi
  fi
  if ! mv -f -- "$tmp" "$BACKUP_DIR/$rel"; then
    fail "$rel: could not move artifact into $BACKUP_DIR"
    return 1
  fi
  if ! manifest_set "$rel" "$hash"; then
    fail "$rel: saved file but could not update $SUMS_FILE"
    return 1
  fi
  printf '[ok] %s (%s, sha256=%s)\n' "$rel" "$(fmt_size "$size")" "$hash"
  return 0
}

# Dump a text command through the temporary root, strip CR, verify non-empty, record.
# $4 = 1 to allow a nonzero remote exit when output was still captured (for lpdump).
dump_text() {
  local rel="$1" cmd="$2" label="${3:-$1}" allow_fail="${4:-0}"
  if artifact_is_current "$rel"; then
    printf '[skip] %s (%s)\n' "$rel" "$REASON"
    return 0
  fi
  if (( DRY_RUN )); then
    if [[ -f "$BACKUP_DIR/$rel" ]]; then
      printf '[dry-run] would refresh %-24s (%s; %s)\n' "$rel" "$label" "$REASON"
    else
      printf '[dry-run] would dump    %-24s (%s)\n' "$rel" "$label"
    fi
    return 0
  fi

  printf '[text] %s -> %s\n' "$label" "$rel"
  local tmp="$TMP_DIR/${rel}.tmp" err="$TMP_DIR/${rel}.err" rc
  rm -f -- "$tmp" "$err"
  R "$cmd" "$TEXT_DUMP_TIMEOUT" 2> "$err" | tr -d '\r' > "$tmp"
  rc=${PIPESTATUS[0]}

  if (( rc != 0 )); then
    if (( allow_fail )) && [[ -s "$tmp" ]]; then
      warn "$label: root command exited $rc; saving best-effort output to $rel"
    else
      fail "$label: root command failed (rc=$rc; timeout ${TEXT_DUMP_TIMEOUT}s)"
      [[ -s "$err" ]] && sed 's/^/  /' "$err" >&2
      [[ -s "$tmp" ]] && sed 's/^/  /' "$tmp" >&2
      rm -f -- "$tmp" "$err"
      record_failure "$rel"
      return 1
    fi
  fi

  if [[ ! -s "$tmp" ]]; then
    fail "$label: command produced no output"
    [[ -s "$err" ]] && sed 's/^/  /' "$err" >&2
    rm -f -- "$tmp" "$err"
    record_failure "$rel"
    return 1
  fi

  if ! commit_artifact "$rel" "$tmp"; then
    rm -f -- "$tmp" "$err"
    record_failure "$rel"
    return 1
  fi
  rm -f -- "$err"
  return 0
}

# Fetch one raw byte range: on-device sha256 -> adb exec-out raw stream -> size check ->
# host sha256 == device sha256. Leaves the verified raw bytes at $5 and hash in FETCHED_SHA256.
fetch_raw_image() {
  local label="$1" hash_cmd="$2" pull_cmd="$3" expected="$4" out_raw="$5" err_file="$6"
  local t_hash t_pull dev_hash host_hash got_size pull_rc t_host
  FETCHED_SHA256=""

  t_hash=$(calc_timeout "$expected" "$DEVICE_HASH_BASE_TIMEOUT" "$DEVICE_HASH_MIN_MIBPS")
  printf '         [%s] on-device sha256 (timeout %ss) ...\n' "$label" "$t_hash"
  if ! dev_hash=$(root_sha256_from_cmd "$hash_cmd" "$t_hash"); then
    fail "$label: on-device sha256 failed or timed out (timeout ${t_hash}s)"
    return 1
  fi

  t_pull=$(calc_timeout "$expected" "$TRANSFER_BASE_TIMEOUT" "$TRANSFER_MIN_MIBPS")
  printf '         [%s] streaming raw via root dd + adb exec-out (timeout %ss) ...\n' "$label" "$t_pull"
  R_EXEC_OUT "$pull_cmd" "$t_pull" > "$out_raw" 2> "$err_file"
  pull_rc=$?
  if (( pull_rc != 0 )); then
    fail "$label: raw transfer failed (rc=$pull_rc; timeout ${t_pull}s)"
    [[ -s "$err_file" ]] && sed 's/^/           /' "$err_file" >&2
    return 1
  fi

  got_size=$(stat -c %s -- "$out_raw" 2>/dev/null) || { fail "$label: transfer produced no output file"; return 1; }
  if (( got_size != expected )); then
    fail "$label: pulled $got_size bytes, expected $expected (truncated transfer or wrong partition size)"
    return 1
  fi

  t_host=$(calc_timeout "$expected" "$HOST_HASH_BASE_TIMEOUT" "$HOST_HASH_MIN_MIBPS")
  if ! host_hash=$(host_sha256 "$out_raw" "$t_host"); then
    fail "$label: host sha256 failed or timed out (timeout ${t_host}s)"
    return 1
  fi
  if [[ "$host_hash" != "$dev_hash" ]]; then
    fail "$label: sha256 mismatch: device=$dev_hash host=$host_hash"
    return 1
  fi
  printf '         [%s] sha256 verified against device: %s\n' "$label" "$host_hash"
  FETCHED_SHA256="$host_hash"
  return 0
}

backup_partition() {
  local name="$1" expected="$2"
  local compress=0
  if (( expected >= GZIP_THRESHOLD_BYTES )); then compress=1; fi
  local ext="img"
  if (( compress )); then ext="img.gz"; fi
  local rel="${name}.${ext}"
  local dest="$BACKUP_DIR/$rel"
  local gz_note=""
  if (( compress )); then gz_note=", gzip"; fi

  if artifact_is_current "$rel"; then
    printf '[skip] %s (%s)\n' "$rel" "$REASON"
    return 0
  fi
  if (( DRY_RUN )); then
    local verb="back up"
    if [[ -f "$dest" ]]; then verb="refresh"; fi
    printf '[dry-run] would %-7s %-14s -> %-22s (%s raw%s; root dd -> adb exec-out)\n' \
      "$verb" "$name" "$rel" "$(fmt_size "$expected")" "$gz_note"
    if [[ "$REASON" != "absent" ]]; then
      printf '          existing state: %s\n' "$REASON"
    fi
    return 0
  fi

  printf '[backup] %s -> %s (%s raw%s)\n' "$name" "$rel" "$(fmt_size "$expected")" "$gz_note"

  local old_bytes need
  old_bytes=$(existing_size "$dest")
  need=$expected
  if (( compress )); then need=$(( need + expected )); fi
  need=$(( need + old_bytes + 16 * 1024 * 1024 ))
  if ! check_free_space "$need" "$rel"; then
    record_failure "$rel"
    return 1
  fi

  local raw_tmp="$TMP_DIR/${rel}.raw"
  local stored_tmp="$TMP_DIR/${rel}.stored"
  local err="$TMP_DIR/${rel}.err"
  rm -f -- "$raw_tmp" "$stored_tmp" "$err"

  local dd_pull="dd if=/dev/block/by-name/$name bs=1048576 2>/dev/null"
  if ! fetch_raw_image "$name" "$dd_pull | sha256sum" "$dd_pull" "$expected" "$raw_tmp" "$err"; then
    rm -f -- "$raw_tmp" "$stored_tmp" "$err"
    record_failure "$rel"
    return 1
  fi
  local dev_hash="$FETCHED_SHA256"

  if (( compress )); then
    local t_gz t_gun gz_rc decomp stored_bytes t_stored final_hash
    t_gz=$(calc_timeout "$expected" "$GZIP_BASE_TIMEOUT" "$GZIP_MIN_MIBPS")
    printf '         [%s] gzip -n -%s -c (timeout %ss) ...\n' "$name" "$GZIP_LEVEL" "$t_gz"
    timeout -k 10 "${t_gz}s" gzip -n "-${GZIP_LEVEL}" -c -- "$raw_tmp" > "$stored_tmp" 2> "$err"
    gz_rc=$?
    if (( gz_rc != 0 )); then
      fail "$name: gzip failed (rc=$gz_rc; timeout ${t_gz}s)"
      [[ -s "$err" ]] && sed 's/^/           /' "$err" >&2
      rm -f -- "$raw_tmp" "$stored_tmp" "$err"
      record_failure "$rel"
      return 1
    fi

    t_gun=$(calc_timeout "$expected" "$GUNZIP_VERIFY_BASE_TIMEOUT" "$GUNZIP_VERIFY_MIN_MIBPS")
    printf '         [%s] verifying gzip round-trip (timeout %ss) ...\n' "$name" "$t_gun"
    if ! decomp=$(timeout -k 10 "${t_gun}s" gzip -dc -- "$stored_tmp" 2>>"$err" | sha256sum); then
      fail "$name: gzip decompression verification failed or timed out (timeout ${t_gun}s)"
      [[ -s "$err" ]] && sed 's/^/           /' "$err" >&2
      rm -f -- "$raw_tmp" "$stored_tmp" "$err"
      record_failure "$rel"
      return 1
    fi
    decomp="${decomp%% *}"
    decomp="${decomp//$'\r'/}"
    decomp="${decomp,,}"
    if [[ "$decomp" != "$dev_hash" ]]; then
      fail "$name: gzip round-trip sha256 mismatch (decompressed $decomp, expected $dev_hash)"
      rm -f -- "$raw_tmp" "$stored_tmp" "$err"
      record_failure "$rel"
      return 1
    fi

    stored_bytes=$(stat -c %s -- "$stored_tmp" 2>/dev/null) || {
      fail "$name: cannot stat compressed output"
      rm -f -- "$raw_tmp" "$stored_tmp" "$err"
      record_failure "$rel"
      return 1
    }
    t_stored=$(calc_timeout "$stored_bytes" "$HOST_HASH_BASE_TIMEOUT" "$HOST_HASH_MIN_MIBPS")
    if ! final_hash=$(host_sha256 "$stored_tmp" "$t_stored"); then
      fail "$name: host sha256 of compressed output failed"
      rm -f -- "$raw_tmp" "$stored_tmp" "$err"
      record_failure "$rel"
      return 1
    fi

    rm -f -- "$raw_tmp" "$err"
    if ! commit_artifact "$rel" "$stored_tmp" "$final_hash"; then
      rm -f -- "$stored_tmp"
      record_failure "$rel"
      return 1
    fi
  else
    rm -f -- "$err"
    if ! commit_artifact "$rel" "$raw_tmp" "$dev_hash"; then
      rm -f -- "$raw_tmp"
      record_failure "$rel"
      return 1
    fi
  fi
  return 0
}

backup_super_head() {
  local rel="super_head_4MiB.bin" expected="$SUPER_HEAD_BYTES"
  local dest="$BACKUP_DIR/$rel"
  if artifact_is_current "$rel"; then
    printf '[skip] %s (%s)\n' "$rel" "$REASON"
    return 0
  fi
  if (( DRY_RUN )); then
    local verb="back up"
    if [[ -f "$dest" ]]; then verb="refresh"; fi
    printf '[dry-run] would %-7s super first 4 MiB metadata -> %s (%s raw; root dd -> adb exec-out)\n' \
      "$verb" "$rel" "$(fmt_size "$expected")"
    if [[ "$REASON" != "absent" ]]; then
      printf '          existing state: %s\n' "$REASON"
    fi
    return 0
  fi

  printf '[backup] super first 4 MiB metadata -> %s (%s raw)\n' "$rel" "$(fmt_size "$expected")"
  local old_bytes need
  old_bytes=$(existing_size "$dest")
  need=$(( expected + old_bytes + 16 * 1024 * 1024 ))
  if ! check_free_space "$need" "$rel"; then
    record_failure "$rel"
    return 1
  fi

  local raw_tmp="$TMP_DIR/${rel}.raw" err="$TMP_DIR/${rel}.err"
  rm -f -- "$raw_tmp" "$err"
  local dd_slice="dd if=/dev/block/by-name/super bs=4096 count=1024 2>/dev/null"
  if ! fetch_raw_image "super metadata" "$dd_slice | sha256sum" "$dd_slice" "$expected" "$raw_tmp" "$err"; then
    rm -f -- "$raw_tmp" "$err"
    record_failure "$rel"
    return 1
  fi
  local dev_hash="$FETCHED_SHA256"
  rm -f -- "$err"
  if ! commit_artifact "$rel" "$raw_tmp" "$dev_hash"; then
    rm -f -- "$raw_tmp"
    record_failure "$rel"
    return 1
  fi
  return 0
}

check_adb() {
  if [[ "$ADB" == */* ]]; then
    if [[ ! -x "$ADB" ]]; then
      fail "adb binary not found or not executable: $ADB"
      return 1
    fi
  elif ! command -v "$ADB" >/dev/null 2>&1; then
    fail "adb binary not found on PATH: $ADB"
    return 1
  fi

  local raw_state rc state
  raw_state=$(timeout -k 5 "${ADB_STATE_TIMEOUT}s" "$ADB" get-state 2>&1 | tr -d '\r')
  rc=$?
  state="${raw_state//[[:space:]]/}"
  if (( rc != 0 )) || [[ "$state" != "device" ]]; then
    fail "adb device with serial $SERIAL is not ready (get-state rc=$rc)"
    [[ -n "$raw_state" ]] && printf '  adb get-state output: %s\n' "$raw_state" >&2
    fail "check USB/debugging with: \"$ADB\" devices  (script targets serial $SERIAL)"
    return 1
  fi
  printf '[ok] adb device %s is online\n' "$SERIAL"
  return 0
}

check_root() {
  local out rc root_line
  out=$(R "id" "$ROOT_TEST_TIMEOUT" 2>&1 | tr -d '\r')
  rc=$?
  if (( rc != 0 )) || [[ ! "$out" =~ (^|[^0-9])uid=0($|[^0-9]) ]]; then
    fail "temporary root daemon is not responding on $SERIAL (su -c id rc=$rc, no uid=0)"
    if [[ -n "$out" ]]; then
      printf '  root test output:\n' >&2
      printf '%s\n' "$out" | sed 's/^/    /' >&2
    fi
    cat >&2 <<EOF

Start the temporary root daemon on the phone, then retry:
  "$ADB" -s "$SERIAL" shell "nohup /data/local/tmp/juniper_root 20 10 > /data/local/tmp/juniper_root_run.log 2>&1 < /dev/null &"
Or with plain adb on PATH:
  adb shell "nohup /data/local/tmp/juniper_root 20 10 > /data/local/tmp/juniper_root_run.log 2>&1 < /dev/null &"

Wait 15-30 seconds for the exploit to finish, confirm root with:
  "$ADB" -s "$SERIAL" shell "/data/local/tmp/juniper_root su -c 'id'"
Then re-run this script. If /data/local/tmp/juniper_root is missing, push the
exploit binary first (see root/exploit/vsmart_kgsl_root.c).
EOF
    return 1
  fi
  root_line="${out%%$'\n'*}"
  printf '[ok] temporary root active: %s\n' "$root_line"
  return 0
}

verify_backups() {
  if [[ ! -f "$SUMS_FILE" ]]; then
    fail "checksum manifest not found: $SUMS_FILE"
    return 1
  fi
  local total=0 ok=0 failed=0 missing=0 mismatch=0
  local line hash rel file size t actual
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ -z "$line" || "$line" == \#* ]] && continue
    total=$((total + 1))
    if [[ ! "$line" =~ ^([0-9a-fA-F]{64})[[:space:]]+\*?(.+)$ ]]; then
      printf '[FAIL] malformed manifest line: %s\n' "$line"
      failed=$((failed + 1))
      continue
    fi
    hash="${BASH_REMATCH[1],,}"
    rel="${BASH_REMATCH[2]}"
    file="$BACKUP_DIR/$rel"
    if [[ ! -f "$file" ]]; then
      printf '[FAIL] %s: missing\n' "$rel"
      missing=$((missing + 1))
      failed=$((failed + 1))
      continue
    fi
    size=$(stat -c %s -- "$file" 2>/dev/null) || size=0
    t=$(calc_timeout "$size" "$HOST_HASH_BASE_TIMEOUT" "$HOST_HASH_MIN_MIBPS")
    if ! actual=$(host_sha256 "$file" "$t"); then
      printf '[FAIL] %s: could not compute sha256 (timeout %ss)\n' "$rel" "$t"
      failed=$((failed + 1))
      continue
    fi
    if [[ "$actual" == "$hash" ]]; then
      printf '[ok]   %s (%s)\n' "$rel" "$(fmt_size "$size")"
      ok=$((ok + 1))
    else
      printf '[FAIL] %s: sha256 mismatch (expected %s, got %s)\n' "$rel" "$hash" "$actual"
      mismatch=$((mismatch + 1))
      failed=$((failed + 1))
    fi
  done < "$SUMS_FILE"

  if (( total == 0 )); then
    warn "checksum manifest is empty: $SUMS_FILE"
  fi
  if (( failed > 0 )); then
    printf '[verify] FAILED: %d checked, %d ok, %d failed (%d missing, %d mismatched)\n' \
      "$total" "$ok" "$failed" "$missing" "$mismatch"
    return 1
  fi
  printf '[verify] OK: %d file(s) verified against %s\n' "$ok" "$SUMS_FILE"
  return 0
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --with-super)  WITH_SUPER=1 ;;
      --with-splash) WITH_SPLASH=1 ;;
      --with-modem)  WITH_MODEM=1 ;;
      --verify)      VERIFY_MODE=1 ;;
      --dry-run)     DRY_RUN=1 ;;
      -h|--help)     usage; exit 0 ;;
      *)             fail "unknown argument: $1"; usage >&2; exit 2 ;;
    esac
    shift
  done
  if (( VERIFY_MODE && DRY_RUN )); then
    fail "--verify and --dry-run cannot be combined"
    exit 2
  fi
}

main() {
  parse_args "$@"

  if ! check_host_tools; then
    exit 1
  fi

  load_manifest

  if (( VERIFY_MODE )); then
    verify_backups
    exit $?
  fi

  if (( DRY_RUN )); then
    printf '[dry-run] backup dir: %s\n' "$BACKUP_DIR"
    printf '[dry-run] target serial: %s (adb: %s); no adb/phone access performed\n' "$SERIAL" "$ADB"
    printf '[dry-run] options: with-super=%d with-splash=%d with-modem=%d; gzip threshold=%s\n' \
      "$WITH_SUPER" "$WITH_SPLASH" "$WITH_MODEM" "$(fmt_size "$GZIP_THRESHOLD_BYTES")"
  else
    check_adb || exit 1
    check_root || exit 1
    if ! mkdir -p -- "$BACKUP_DIR"; then
      fail "could not create backup directory: $BACKUP_DIR"
      exit 1
    fi
    if ! TMP_DIR=$(mktemp -d "${BACKUP_DIR%/}/.tmp.XXXXXX"); then
      fail "could not create temporary directory under $BACKUP_DIR"
      exit 1
    fi
    trap cleanup_tmp EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    printf '[info] target serial: %s\n' "$SERIAL"
    printf '[info] backup dir: %s\n' "$BACKUP_DIR"
    printf '[info] manifest: %s\n' "$SUMS_FILE"
    printf '[info] gzip threshold: %s (raw files >= threshold are stored as .img.gz)\n' "$(fmt_size "$GZIP_THRESHOLD_BYTES")"
  fi

  printf '\n== Text state dumps ==\n'
  dump_text "getprop.txt" "getprop" "getprop"
  dump_text "proc_cmdline.txt" "cat /proc/cmdline" "cat /proc/cmdline"
  dump_text "proc_partitions.txt" "cat /proc/partitions" "cat /proc/partitions"
  dump_text "ls_by_name.txt" "ls -l /dev/block/by-name" "ls -l /dev/block/by-name"
  dump_text "by_name_map.txt" \
    'for f in /dev/block/by-name/*; do printf "%s -> %s\n" "$f" "$(readlink "$f")"; done' \
    "by-name symlink map"
  dump_text "proc_iomem.txt" "cat /proc/iomem" "cat /proc/iomem"

  printf '\n== Super partition metadata ==\n'
  # lpdump is best-effort: on the live Android 10 build it fails (no lpdump service).
  dump_text "lpdump.txt" "lpdump 2>&1" "lpdump (best effort)" 1
  backup_super_head

  printf '\n== Critical partitions ==\n'
  local item name expected
  for item in "${DEFAULT_PARTITIONS[@]}"; do
    name="${item%%:*}"
    expected="${item##*:}"
    backup_partition "$name" "$expected"
  done

  if (( WITH_SPLASH )); then
    printf '\n== Optional partition: splash ==\n'
    backup_partition "splash" "$SPLASH_BYTES"
  fi
  if (( WITH_MODEM )); then
    printf '\n== Optional partition: modem ==\n'
    backup_partition "modem" "$MODEM_BYTES"
  fi
  if (( WITH_SUPER )); then
    printf '\n== Optional partition: full super (4.5 GiB) ==\n'
    backup_partition "super" "$SUPER_BYTES"
  fi

  if (( DRY_RUN )); then
    printf '\n[dry-run] plan complete; no adb/phone access was performed and no files were written\n'
    exit 0
  fi

  printf '\n'
  if (( FAILURES > 0 )); then
    printf '[done] FAILED: %d item(s) failed:' "$FAILURES"
    printf ' %s' "${FAILED_ITEMS[@]}"
    printf '\n[done] successful items remain recorded in %s\n' "$SUMS_FILE"
    exit 1
  fi
  printf '[done] all requested backups verified and recorded in %s\n' "$SUMS_FILE"
  exit 0
}

main "$@"
