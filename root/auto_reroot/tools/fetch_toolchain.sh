#!/usr/bin/env bash
# Fetch the minimal Android SDK pieces needed for a gradle-less APK build:
#   build-tools 29.0.3  (aapt2, d8, zipalign, apksigner)
#   platform android-29 (android.jar)
# Runs inside WSL Debian. Idempotent: skips anything already extracted.
set -euo pipefail

CACHE="${AUTO_REROOT_TOOLCHAIN:-/root/.cache/auto_reroot_tools}"
BT_ZIP="build-tools_r29.0.3-linux.zip"
PF_ZIP="platform-29_r05.zip"
BT_URL="https://dl.google.com/android/repository/${BT_ZIP}"
PF_URL="https://dl.google.com/android/repository/${PF_ZIP}"

mkdir -p "$CACHE"
cd "$CACHE"

fetch() {
  local url="$1" out="$2"
  if [ -s "$out" ]; then
    echo "[fetch] cached $out ($(stat -c %s "$out") bytes)"
    return 0
  fi
  echo "[fetch] downloading $url"
  curl -fL --retry 3 --connect-timeout 20 -o "$out.part" "$url"
  mv "$out.part" "$out"
  echo "[fetch] got $out ($(stat -c %s "$out") bytes)"
}

if [ ! -x "$CACHE/build-tools/29.0.3/aapt2" ]; then
  fetch "$BT_URL" "$CACHE/$BT_ZIP"
  rm -rf "$CACHE/bt_tmp" && mkdir -p "$CACHE/bt_tmp"
  unzip -q -o "$CACHE/$BT_ZIP" -d "$CACHE/bt_tmp"
  # The zip contains android-9/ or android-10/ depending on revision; normalise.
  rm -rf "$CACHE/build-tools"
  mkdir -p "$CACHE/build-tools"
  mv "$CACHE/bt_tmp"/* "$CACHE/build-tools/29.0.3"
  rmdir "$CACHE/bt_tmp" 2>/dev/null || true
fi

if [ ! -f "$CACHE/platforms/android-29/android.jar" ]; then
  fetch "$PF_URL" "$CACHE/$PF_ZIP"
  rm -rf "$CACHE/pf_tmp" && mkdir -p "$CACHE/pf_tmp"
  unzip -q -o "$CACHE/$PF_ZIP" -d "$CACHE/pf_tmp"
  rm -rf "$CACHE/platforms/android-29"
  mkdir -p "$CACHE/platforms"
  mv "$CACHE/pf_tmp"/* "$CACHE/platforms/android-29"
  rmdir "$CACHE/pf_tmp" 2>/dev/null || true
fi

ls -la "$CACHE/build-tools/29.0.3/aapt2" "$CACHE/build-tools/29.0.3/d8" \
       "$CACHE/build-tools/29.0.3/zipalign" "$CACHE/build-tools/29.0.3/apksigner" \
       "$CACHE/platforms/android-29/android.jar"
echo "[fetch] toolchain ready in $CACHE"
