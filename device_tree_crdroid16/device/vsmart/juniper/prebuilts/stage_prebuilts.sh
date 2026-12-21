#!/usr/bin/env bash
#
# stage_prebuilts.sh — copy the juniper prebuilt kernel payloads into
# device/vsmart/juniper/prebuilts/kernel/ and verify every size + sha256.
#
#   stage_prebuilts.sh           copy (if needed) and verify
#   stage_prebuilts.sh --check   verify only, never writes
#
# Sources (workspace root = 5 levels above this script):
#   agents_out/_r3_103/Image.gz              R3-103 combined v2 kernel
#   device_tree_juniper/prebuilt/dtbo.img    stock DTBO table (trimmed, no AVB footer)
#   device_tree_juniper/prebuilt/dtb/0?.dtb  9 stock juniper DTBs (stock boot dtb)
#
# Binaries are intentionally NOT committed: prebuilts/kernel/ holds only .keep in git.
# Details and provenance: prebuilts/PREBUILTS.md, prebuilts/README.md.
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="$(cd "$HERE/../../../../.." && pwd)"
KDIR="$HERE/kernel"
DDIR="$KDIR/dtb"

SRC_IMG="$WS/agents_out/_r3_103/Image.gz"
SRC_DTBO="$WS/device_tree_juniper/prebuilt/dtbo.img"
SRC_DTBDIR="$WS/device_tree_juniper/prebuilt/dtb"

IMG_SHA=94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da
IMG_SIZE=11035191
DTBO_SHA=79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498
DTBO_SIZE=117968
DTB_CONCAT_SHA=1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8
DTB_CONCAT_SIZE=512494

# name:sha256:size
DTBS=(
  "00.dtb:b9157f69ca534ee022aeab18f00fc61b345c06372189af7cad1c7bf84ece04c1:54743"
  "01.dtb:073fb1995bc30c53d9db6f0a702b8c9e61a1bf626cea7e23f33a5d7a29db5c42:33269"
  "02.dtb:c870adec605c0109630d34f4f5207655c09bdb58f382278f5891587faa8955c6:4065"
  "03.dtb:75df380a33f37803e360c7c25f181ae57a4dacdd6e1e22061470edbef0f76b97:46749"
  "04.dtb:daac83fa3cf8e5ca0bc4a387cb830dd3021151197f9d60ea438c53ac546dd640:5306"
  "05.dtb:aef4a1c033c98c54dfc3dbe54d18c13babe7573eb6aa04862ee7af1070832151:4753"
  "06.dtb:1cb26c9a5b46ce04f4d750f2442770eca00cddf365df96cbe220640e338acc3a:27379"
  "07.dtb:360c8521c0e787e732586f335959dc1ee99960fa50b1d9af8e600ef797667142:336057"
  "08.dtb:c3c97b718d3ad95bb97337cde512600530c0b31c550e203972b52371cdcfff38:173"
)

CHECK_ONLY=0
case "${1:-}" in
  --check) CHECK_ONLY=1 ;;
  "") ;;
  -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
  *) echo "unknown option: $1 (use --check or no argument)" >&2; exit 2 ;;
esac

fail=0
say() { printf '%s\n' "$*"; }

check_file() { # path expected_sha expected_size label
  local path="$1" want_sha="$2" want_size="$3" label="$4"
  if [ ! -f "$path" ]; then
    say "MISSING  $label ($path)"
    fail=1
    return 1
  fi
  local got_size got_sha
  got_size=$(wc -c < "$path" | tr -d ' ')
  got_sha=$(sha256sum "$path" | awk '{print $1}')
  if [ "$got_size" = "$want_size" ] && [ "$got_sha" = "$want_sha" ]; then
    say "OK       $label  $got_size B  $got_sha"
    return 0
  fi
  say "MISMATCH $label  size=$got_size (want $want_size)  sha256=$got_sha (want $want_sha)"
  fail=1
  return 1
}

if [ "$CHECK_ONLY" = 0 ]; then
  say "workspace: $WS"
  mkdir -p "$DDIR"
  if [ -f "$SRC_IMG" ]; then cp -f "$SRC_IMG" "$KDIR/Image.gz"; else say "MISSING SOURCE $SRC_IMG"; fail=1; fi
  if [ -f "$SRC_DTBO" ]; then cp -f "$SRC_DTBO" "$KDIR/dtbo.img"; else say "MISSING SOURCE $SRC_DTBO"; fail=1; fi
  for ent in "${DTBS[@]}"; do
    IFS=: read -r name _ _ <<<"$ent"
    if [ -f "$SRC_DTBDIR/$name" ]; then cp -f "$SRC_DTBDIR/$name" "$DDIR/$name"; else say "MISSING SOURCE $SRC_DTBDIR/$name"; fail=1; fi
  done
else
  say "check-only (no files written)"
fi

say "--- verify staged files under ${KDIR}"
check_file "$KDIR/Image.gz" "$IMG_SHA" "$IMG_SIZE" "Image.gz" || true
check_file "$KDIR/dtbo.img" "$DTBO_SHA" "$DTBO_SIZE" "dtbo.img" || true

for ent in "${DTBS[@]}"; do
  IFS=: read -r name sha size <<<"$ent"
  check_file "$DDIR/$name" "$sha" "$size" "dtb/$name" || true
done

if [ -d "$DDIR" ] && [ "$(ls "$DDIR"/*.dtb 2>/dev/null | wc -l | tr -d ' ')" = "9" ]; then
  cat_size=$(cat "$DDIR"/*.dtb | wc -c | tr -d ' ')
  cat_sha=$(cat "$DDIR"/*.dtb | sha256sum | awk '{print $1}')
  if [ "$cat_size" = "$DTB_CONCAT_SIZE" ] && [ "$cat_sha" = "$DTB_CONCAT_SHA" ]; then
    say "OK       dtb 00..08 concatenated  $cat_size B  $cat_sha"
  else
    say "MISMATCH dtb 00..08 concatenated  size=$cat_size (want $DTB_CONCAT_SIZE)  sha256=$cat_sha (want $DTB_CONCAT_SHA)"
    fail=1
  fi
else
  say "MISSING  dtb/ must contain exactly 9 files 00.dtb..08.dtb"
  fail=1
fi

if [ "$fail" = 0 ]; then
  say "=== stage_prebuilts: ALL OK ==="
else
  say "=== stage_prebuilts: FAILED (see above) ==="
fi
exit "$fail"
