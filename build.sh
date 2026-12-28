#!/usr/bin/env bash
# Manual build (aapt2 + javac + d8 + apksigner), arm64-v8a only.
set -euo pipefail
cd "$(dirname "$0")"
TOOLS="$HOME/workspace/tryon-app-android/tools"
export JAVA_HOME="$TOOLS/jdk"; export PATH="$JAVA_HOME/bin:$PATH"
BT="$TOOLS/sdk/build-tools/android-14"; AJAR="$TOOLS/sdk/platforms/android-34/android.jar"
SRC="app/src/main"; OUT="build"; rm -rf "$OUT"; mkdir -p "$OUT/classes" "$OUT/dex" "$OUT/libs"

# Extract TFLite classes + arm64 native lib only (keeps APK small).
python3 - <<'PY'
import zipfile, os
for aar in ['work/tensorflow-lite-2.14.0.aar', 'work/tensorflow-lite-api-2.14.0.aar']:
    z = zipfile.ZipFile(aar)
    name = os.path.basename(aar).replace('.aar', '.jar')
    open(os.path.join('build/libs', name), 'wb').write(z.read('classes.jar'))
z = zipfile.ZipFile('work/tensorflow-lite-2.14.0.aar')
os.makedirs('build/jni/arm64-v8a', exist_ok=True)
open('build/jni/arm64-v8a/libtensorflowlite_jni.so', 'wb').write(
    z.read('jni/arm64-v8a/libtensorflowlite_jni.so'))
PY

"$BT/aapt2" compile --dir "$SRC/res" -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/app-unsigned.apk" -I "$AJAR" --manifest "$SRC/AndroidManifest.xml" -A "$SRC/assets" \
  -0 tflite \
  --min-sdk-version 26 --target-sdk-version 34 --version-code 2 --version-name 2.0-core-test "$OUT/res.zip"
javac -encoding UTF-8 -cp "$AJAR:$OUT/libs/tensorflow-lite-2.14.0.jar:$OUT/libs/tensorflow-lite-api-2.14.0.jar" \
  -d "$OUT/classes" $(find "$SRC/java" -name '*.java')
"$BT/d8" --lib "$AJAR" --min-api 26 --output "$OUT/dex" \
  $(find "$OUT/classes" -name '*.class') "$OUT/libs/tensorflow-lite-2.14.0.jar" "$OUT/libs/tensorflow-lite-api-2.14.0.jar"
python3 - "$OUT/app-unsigned.apk" "$OUT/dex/classes.dex" "$OUT/jni/arm64-v8a/libtensorflowlite_jni.so" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], 'a', zipfile.ZIP_DEFLATED) as z:
    z.write(sys.argv[2], 'classes.dex')
    # Native lib stored uncompressed for direct loading.
    z.write(sys.argv[3], 'lib/arm64-v8a/libtensorflowlite_jni.so', compress_type=zipfile.ZIP_STORED)
PY
"$BT/zipalign" -p -f 4 "$OUT/app-unsigned.apk" "$OUT/app-aligned.apk"
mkdir -p "$HOME/workspace/your_files/attendance-app-v2"
"$BT/apksigner" sign --ks release.keystore --ks-pass "pass:${KEYSTORE_PASSWORD:?set KEYSTORE_PASSWORD}" --key-pass "pass:${KEYSTORE_PASSWORD}" \
  --out "$HOME/workspace/your_files/attendance-app-v2/attendance-core-test.apk" "$OUT/app-aligned.apk"
"$BT/apksigner" verify --verbose --print-certs "$HOME/workspace/your_files/attendance-app-v2/attendance-core-test.apk"
"$BT/aapt2" dump badging "$HOME/workspace/your_files/attendance-app-v2/attendance-core-test.apk" | head -20
"$BT/aapt2" dump permissions "$HOME/workspace/your_files/attendance-app-v2/attendance-core-test.apk"
ls -lh "$HOME/workspace/your_files/attendance-app-v2/attendance-core-test.apk"
