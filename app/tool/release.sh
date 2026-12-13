#!/usr/bin/env bash
# Builds the Play bundle (AAB) and one APK per phone type, signed with the upload key.
# Usage: app/tool/release.sh [out_dir]   (see docs/RELEASING.md)
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$HOME/bubblelibre-releases}"

[ -f android/key.properties ] || { echo "No android/key.properties: Play refuses debug-signed builds. See docs/RELEASING.md." >&2; exit 1; }

name=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
code=$(tool/version_code.sh "$name")
export CMAKE_BUILD_PARALLEL_LEVEL=2 MAKEFLAGS=-j2

flutter build appbundle --release --build-name "$name" --build-number "$code"
# no +1000/+2000 per phone type: the APKs carry the AAB's code, so a Play update installs over a sent APK
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --build-name "$name" --build-number "$code" \
  --android-project-arg force-version-code-ignoring-abi=true

mkdir -p "$out"
cp build/app/outputs/bundle/release/app-release.aab "$out/bubblelibre-$name.aab"
for f in build/app/outputs/flutter-apk/app-*-release.apk; do
  abi=$(basename "$f" | sed 's/app-\(.*\)-release.apk/\1/')
  cp "$f" "$out/bubblelibre-$name-$abi.apk"
done
rm -rf build   # the disk is small
ls -lh "$out" | grep -- "-$name"
echo "versionName $name, versionCode $code"
