#!/usr/bin/env bash
# Gradle-less APK build for root/auto_reroot (runs inside WSL Debian).
#
#   bash tools/build_apk.sh
#
# Toolchain (auto-downloaded into /root/.cache/auto_reroot_tools by
# tools/fetch_toolchain.sh if missing):
#   build-tools 29.0.3  -> aapt2, d8, zipalign, apksigner
#   platform android-29 -> android.jar
# JDK: /opt/temurin11 (or $JAVA_HOME / javac on PATH).
#
# Pipeline: aapt2 compile -> aapt2 link -> javac -> d8 -> zip (dex + lib) ->
#           zipalign -> apksigner sign -> badging/sha256 evidence.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
APP_DIR="$ROOT_DIR/app"
OUT_DIR="$ROOT_DIR/dist"
TOOLCHAIN="${AUTO_REROOT_TOOLCHAIN:-/root/.cache/auto_reroot_tools}"
BUILD="$TOOLCHAIN/build"
BT="$TOOLCHAIN/build-tools/29.0.3"
ANDROID_JAR="$TOOLCHAIN/platforms/android-29/android.jar"

if [ -d /opt/temurin11/bin ]; then
  export JAVA_HOME=/opt/temurin11
  export PATH="$JAVA_HOME/bin:$PATH"
fi
for tool in javac java keytool; do
  command -v "$tool" >/dev/null || { echo "ERROR: $tool not found (need a JDK)" >&2; exit 1; }
done
command -v zip >/dev/null || { echo "ERROR: zip not found" >&2; exit 1; }

if [ ! -x "$BT/aapt2" ] || [ ! -f "$ANDROID_JAR" ]; then
  echo "[build] toolchain missing, fetching..."
  bash "$SCRIPT_DIR/fetch_toolchain.sh"
fi

mkdir -p "$OUT_DIR"
rm -rf "$BUILD"
mkdir -p "$BUILD/gen" "$BUILD/classes" "$BUILD/dex" "$BUILD/stage/lib/arm64-v8a"

echo "[build] aapt2 compile res/"
"$BT/aapt2" compile --dir "$APP_DIR/res" -o "$BUILD/res.zip"

echo "[build] aapt2 link"
"$BT/aapt2" link \
  -o "$BUILD/base.apk" \
  -I "$ANDROID_JAR" \
  --manifest "$APP_DIR/AndroidManifest.xml" \
  --java "$BUILD/gen" \
  --min-sdk-version 29 \
  --target-sdk-version 29 \
  "$BUILD/res.zip"

echo "[build] javac"
find "$APP_DIR/src" "$BUILD/gen" -name '*.java' > "$BUILD/sources.txt"
cat "$BUILD/sources.txt"
javac -encoding UTF-8 -source 8 -target 8 -Xlint:-options \
  -bootclasspath "$ANDROID_JAR" -d "$BUILD/classes" @"$BUILD/sources.txt"

echo "[build] d8"
find "$BUILD/classes" -name '*.class' > "$BUILD/classes.txt"
"$BT/d8" --release --min-api 29 --lib "$ANDROID_JAR" --output "$BUILD/dex" @"$BUILD/classes.txt"

echo "[build] package dex + native lib"
cp "$BUILD/dex/classes.dex" "$BUILD/stage/classes.dex"
cp "$APP_DIR/jniLibs/arm64-v8a/libjuniper_root_v4.so" \
   "$BUILD/stage/lib/arm64-v8a/libjuniper_root_v4.so"
( cd "$BUILD/stage" && zip -q -r "$BUILD/base.apk" classes.dex lib )

echo "[build] zipalign"
"$BT/zipalign" -f -p 4 "$BUILD/base.apk" "$BUILD/aligned.apk"

KS="$TOOLCHAIN/debug.keystore"
if [ ! -f "$KS" ]; then
  echo "[build] generating debug keystore"
  keytool -genkeypair -keystore "$KS" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US"
fi

echo "[build] apksigner sign"
"$BT/apksigner" sign \
  --ks "$KS" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey \
  --min-sdk-version 29 --v1-signing-enabled true --v2-signing-enabled true \
  --out "$OUT_DIR/auto_reroot.apk" "$BUILD/aligned.apk"

echo "[build] verify + evidence"
"$BT/apksigner" verify --verbose --print-certs "$OUT_DIR/auto_reroot.apk" > "$OUT_DIR/apksigner_verify.txt" 2>&1
"$BT/aapt2" dump badging "$OUT_DIR/auto_reroot.apk" > "$OUT_DIR/aapt2_badging.txt" 2>&1
"$BT/aapt2" dump xmltree "$OUT_DIR/auto_reroot.apk" --file AndroidManifest.xml > "$OUT_DIR/aapt2_manifest_xmltree.txt" 2>&1
( cd "$OUT_DIR" && sha256sum auto_reroot.apk > auto_reroot.apk.sha256 )
unzip -l "$OUT_DIR/auto_reroot.apk" > "$OUT_DIR/apk_listing.txt"

cat "$OUT_DIR/auto_reroot.apk.sha256"
echo "[build] APK: $OUT_DIR/auto_reroot.apk"
ls -la "$OUT_DIR/auto_reroot.apk"
