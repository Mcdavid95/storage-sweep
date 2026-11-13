#!/bin/sh
# Builds StorageSweep.app with plain swiftc — no Xcode project, no dependencies.
#   ARCHS="arm64 x86_64" ./build.sh   → universal app (release.sh does this)
#   VERSION=1.1 ./build.sh            → version shown in Finder / About
set -e
cd "$(dirname "$0")"

ARCHS=${ARCHS:-$(uname -m)}
VERSION=${VERSION:-1.0}

# Which macOS SDK to compile against. From the macOS 27 SDK on, SwiftUI's @State is a macro whose
# compiler plugin (SwiftUIMacros) ships with Xcode but not with the Command Line Tools, so a
# CLT-only Mac falls back to the newest macOS 26 SDK. Override with SDK=/path/to/MacOSX.sdk.
# `--sdk macosx` matters: plain `xcrun --show-sdk-path` can keep returning the Command Line Tools
# SDK even after `xcode-select` points at Xcode.
if [ -z "$SDK" ]; then
  SDK=$(xcrun --sdk macosx --show-sdk-path)
  SDKVER=$(xcrun --sdk macosx --show-sdk-version)
  TOOLCHAIN=$(dirname "$(dirname "$(xcrun --sdk macosx --find swiftc)")")
  PLATFORM=$(xcrun --sdk macosx --show-sdk-platform-path 2>/dev/null)
  HAS_MACROS=0   # Xcode keeps the plugin in the platform folder; check the toolchain too
  for d in "$TOOLCHAIN/lib/swift/host/plugins" "$PLATFORM/Developer/usr/lib/swift/host/plugins"; do
    ls "$d"/*SwiftUIMacros* >/dev/null 2>&1 && HAS_MACROS=1
  done
  if [ "$(echo "$SDKVER" | cut -d. -f1)" -ge 27 ] && [ "$HAS_MACROS" = 0 ]; then
    OLDER=$(ls -d "$(dirname "$SDK")"/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1)
    [ -n "$OLDER" ] || { echo "The macOS $SDKVER SDK needs Xcode's SwiftUI macro plugin. Install Xcode, or a macOS 26 SDK, or pass SDK=…"; exit 1; }
    echo "Using $(basename "$OLDER") (the macOS $SDKVER SDK needs Xcode for SwiftUI's @State macro)"
    SDK=$OLDER
  fi
fi

APP=build/StorageSweep.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp assets/AppIcon.icns "$APP/Contents/Resources/"   # regenerate with tools/make-icon.swift

SLICES=""
for arch in $ARCHS; do
  swiftc -Osize -swift-version 5 -parse-as-library -sdk "$SDK" \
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
