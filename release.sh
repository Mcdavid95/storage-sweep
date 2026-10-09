#!/bin/sh
# Makes dist/StorageSweep.dmg: universal app (Apple Silicon + Intel), an Applications shortcut
# and "How to open.txt". The app is ad-hoc signed, not notarized, so first-time users follow
# those instructions. The DMG name has no version on purpose, so the GitHub link
# .../releases/latest/download/StorageSweep.dmg always points at the newest release.
#   VERSION=1.1 ./release.sh
set -e
cd "$(dirname "$0")"

VERSION=${VERSION:-1.0}
ARCHS="arm64 x86_64" VERSION="$VERSION" ./build.sh

STAGE="build/release"
rm -rf "$STAGE"
mkdir -p "$STAGE" dist
cp -R build/StorageSweep.app "$STAGE/Storage Sweep.app"
cp "assets/How to open.txt" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
codesign --verify --deep --strict "$STAGE/Storage Sweep.app"

DMG="dist/StorageSweep.dmg"
rm -f "$DMG"
# ULMO = LZMA-compressed, read-only (macOS 10.15+): the smallest standard DMG format
hdiutil create -quiet -volname "Storage Sweep $VERSION" -srcfolder "$STAGE" -fs HFS+ -format ULMO "$DMG"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
rm -rf "$STAGE"
echo "Ready to share: $DMG ($(du -h "$DMG" | cut -f1)), version $VERSION"
