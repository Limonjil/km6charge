#!/bin/sh
# Builds dist/km6charge-tile.apk (QS tile, no Gradle).
# Needs: JDK 17+, an Android platform jar (android.jar), d8 and apksigner jars,
# python 3, and a signing keystore. aapt2/zipalign are used when present.
# The default key is a local dev key: override ISLAND_KS, ISLAND_KS_PASS and
# ISLAND_KS_ALIAS with a real release key before publishing.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
KS=${ISLAND_KS:-$HOME/.android/km6-tile.jks}
KS_PASS=${ISLAND_KS_PASS:-android}
KS_ALIAS=${ISLAND_KS_ALIAS:-k}
OUT="$ROOT/build/tile"
REL=build/tile
APK="$ROOT/dist/km6charge-tile.apk"
cd "$ROOT"

# Probe the toolchain: paths differ per machine, names differ per OS.
first() { for f in "$@"; do [ -e "$f" ] && { echo "$f"; return 0; }; done; return 1; }
ANDROID_JAR=${ANDROID_JAR:-$(first \
  "$HOME/Desktop/android/android-sdk/platforms/android-35/android.jar" \
  "$HOME/Desktop/calls/work/sdk/android-35/android.jar" \
  "${ANDROID_SDK:-/nonexistent}/platforms/android-35/android.jar")} || {
  echo "android.jar not found; set ANDROID_JAR" >&2; exit 1; }
D8_JAR=$(first "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/lib/d8.jar" \
  "$HOME/Desktop/calls/work/sdk/build-tools/lib/d8.jar") || {
  echo "d8.jar not found; set D8_JAR" >&2; exit 1; }
APKSIGNER_JAR=$(first "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/lib/apksigner.jar" \
  "$HOME/Desktop/calls/work/sdk/build-tools/lib/apksigner.jar") || {
  echo "apksigner.jar not found; set APKSIGNER_JAR" >&2; exit 1; }
AAPT2=$(first "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/aapt2.exe" \
             "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/aapt2") || AAPT2=
ZIPALIGN=$(first "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/zipalign.exe" \
                 "$HOME/Desktop/android/android-sdk/build-tools/35.0.0/zipalign") || ZIPALIGN=
[ -e "$KS" ] || { echo "missing keystore: $KS" >&2; exit 1; }

# The release APK is replaced only at the end: a failed build keeps the old one.
mkdir -p "$OUT/dex" "$OUT/gen" "$ROOT/dist"
rm -rf "$OUT/classes"
mkdir -p "$OUT/classes"

if [ -n "$AAPT2" ]; then
  echo "== aapt2"
  rm -rf "$OUT/gen" "$OUT/res.zip"
  "$AAPT2" compile --dir "tile/res" -o "$REL/res.zip"
  "$AAPT2" link -I "$ANDROID_JAR" --manifest tile/AndroidManifest.xml \
      --min-sdk-version 34 --target-sdk-version 35 \
      -o "$OUT/base.apk" --java "$OUT/gen" "$REL/res.zip"
elif [ -f "$OUT/base.apk" ]; then
  echo "== no aapt2: reusing $REL/base.apk (resources unchanged)"
else
  echo "aapt2 not found and no $REL/base.apk to reuse" >&2
  exit 1
fi

echo "== javac"
find tile/src "$REL/gen" -name '*.java' > "$OUT/sources.txt"
javac -encoding UTF-8 --release 17 -cp "$ANDROID_JAR" -d "$REL/classes" @"$OUT/sources.txt"

echo "== d8"
find "$REL/classes" -name '*.class' > "$OUT/classes.txt"
rm -f "$REL/dex/classes.dex"
java -cp "$D8_JAR" com.android.tools.r8.D8 --lib "$ANDROID_JAR" --min-api 34 \
    --output "$REL/dex" $(cat "$OUT/classes.txt")

echo "== package"
cp "$OUT/base.apk" "$OUT/unsigned.apk"
PY=
for c in python3 python; do
  "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' 2>/dev/null && { PY=$c; break; }
done
[ -n "$PY" ] || { echo "python 3 not found" >&2; exit 1; }
"$PY" - "$OUT/unsigned.apk" "$OUT/dex/classes.dex" <<'PY'
import sys, zipfile
apk, dex = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk) as z:
    keep = [(i, z.read(i.filename)) for i in z.infolist() if i.filename != "classes.dex"]
with zipfile.ZipFile(apk, "w", zipfile.ZIP_DEFLATED) as z:
    for info, data in keep:
        z.writestr(info, data)
    z.write(dex, "classes.dex")
PY

if [ -n "$ZIPALIGN" ]; then
  echo "== zipalign"
  "$ZIPALIGN" -f 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
else
  echo "== no zipalign: signing the unsigned APK (no .so inside, alignment is cosmetic)"
  cp "$OUT/unsigned.apk" "$OUT/aligned.apk"
fi

echo "== sign"
java -jar "$APKSIGNER_JAR" sign --ks "$KS" --ks-pass "pass:$KS_PASS" \
    --key-pass "pass:$KS_PASS" --ks-key-alias "$KS_ALIAS" \
    --v4-signing-enabled false --out "$APK" "$OUT/aligned.apk"
echo "built: $APK"
