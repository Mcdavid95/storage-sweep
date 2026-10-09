#!/bin/sh
# Builds StorageSweep.app with plain swiftc — no Xcode project, no dependencies.
#   ARCHS="arm64 x86_64" ./build.sh   → universal app (release.sh does this)
#   VERSION=1.1 ./build.sh            → version shown in Finder / About
set -e
cd "$(dirname "$0")"

ARCHS=${ARCHS:-$(uname -m)}
VERSION=${VERSION:-1.0}

APP=build/StorageSweep.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp assets/AppIcon.icns "$APP/Contents/Resources/"   # regenerate with tools/make-icon.swift

SLICES=""
for arch in $ARCHS; do
  swiftc -Osize -swift-version 5 -parse-as-library \
    -target "$arch-apple-macos14.0" \
    Sources/*.swift -o "build/StorageSweep-$arch"
  SLICES="$SLICES build/StorageSweep-$arch"
done
lipo -create $SLICES -output "$APP/Contents/MacOS/StorageSweep"
rm -f $SLICES

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Storage Sweep</string>
  <key>CFBundleDisplayName</key><string>Storage Sweep</string>
  <key>CFBundleIdentifier</key><string>com.mcdavid95.storagesweep</string>
  <key>CFBundleExecutable</key><string>StorageSweep</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Storage Sweep measures folder sizes. Nothing is read or uploaded.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Storage Sweep measures folder sizes. Nothing is read or uploaded.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Storage Sweep measures folder sizes. Nothing is read or uploaded.</string>
</dict>
</plist>
PLIST

strip -x "$APP/Contents/MacOS/StorageSweep" 2>/dev/null   # drop local symbols: ~60% smaller binary (re-signed below)
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP $VERSION for $ARCHS ($(du -sh "$APP" | cut -f1))"
