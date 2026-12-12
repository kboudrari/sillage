#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
destination="${1:-$PWD/build}"
mkdir -p "$destination/Sillage.app/Contents/MacOS" "$destination/Sillage.app/Contents/Resources"
build_args=(-c release --scratch-path "$destination/.swift-build" --disable-sandbox)
swift build "${build_args[@]}"
bin_dir=$(swift build "${build_args[@]}" --show-bin-path)
cp "$bin_dir/Sillage" "$destination/Sillage.app/Contents/MacOS/Sillage"
cp Sillage.icns "$destination/Sillage.app/Contents/Resources/"
cp Info.plist "$destination/Sillage.app/Contents/Info.plist"
codesign --force --sign - "$destination/Sillage.app"
codesign --verify --strict "$destination/Sillage.app"
echo "$destination/Sillage.app"
