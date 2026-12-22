#!/usr/bin/env bash
# Builds the Google Play bundle (AAB) and one APK per phone type, signed with the upload key.
# Usage: app/tool/release.sh [out_dir]   (see docs/RELEASING.md)
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$HOME/bubblelibre-releases}"

[ -f android/key.properties ] || { echo "No android/key.properties: a debug-signed build can't update the app teachers have. See docs/RELEASING.md." >&2; exit 1; }

name=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
code=$(tool/version_code.sh "$name")
export CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2

flutter build appbundle --release --build-name "$name" --build-number "$code"
aab=build/app/outputs/bundle/release/app-release.aab
# the listing and the Data safety form promise it
unzip -p "$aab" base/manifest/AndroidManifest.xml > build/manifest   # its own line: a failed unzip stops the script
if grep -qa 'android.permission.INTERNET' build/manifest; then
  echo "The bundle asks for the INTERNET permission." >&2; exit 1
fi
# no +1000/+2000 per phone type: the APKs carry the bundle's code, so a Play update installs over an APK
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --build-name "$name" --build-number "$code" \
  --android-project-arg force-version-code-ignoring-abi=true

mkdir -p "$out"
cp "$aab" "$out/bubblelibre-$name.aab"
for f in build/app/outputs/flutter-apk/app-*-release.apk; do
  abi=$(basename "$f" | sed 's/app-\(.*\)-release.apk/\1/')
  cp "$f" "$out/bubblelibre-$name-$abi.apk"
done
rm -rf build   # the disk is small
ls -lh "$out" | grep -- "-$name"
echo "versionName $name, versionCode $code"
