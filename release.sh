#!/bin/sh
# Makes dist/StorageSweep.dmg: universal app (Apple Silicon + Intel) and an Applications shortcut.
#
# With a Developer ID identity (SIGN_ID, a certificate SHA-1 or name) the app and DMG are signed
# with the hardened runtime, notarized by Apple and stapled, so they open with a normal
# double-click. Notarization uses the `notarytool store-credentials` profile in NOTARY_PROFILE.
# Without SIGN_ID the app stays ad-hoc signed and the DMG carries the "Open Anyway" instructions.
#
# The DMG name has no version on purpose; cloudflare/publish.sh puts it behind the versioned links.
#   VERSION=1.1 ./release.sh
#   VERSION=1.1 SIGN_ID=- ./release.sh        # force an unsigned build
#   VERSION=1.1 APP_NOTARY_ID=<id> ./release.sh   # resume: Apple is still notarizing the app
#                                                 # already in build/, so wait for it instead
set -e
cd "$(dirname "$0")"

VERSION=${VERSION:-1.0}
SIGN_ID=${SIGN_ID:-5BA7D5126755DBEC6A1CDAE58FF0FAA1FFF5E74F}   # Developer ID Application (2FHVFN9BUP)
NOTARY_PROFILE=${NOTARY_PROFILE:-storage-sweep}
NOTARY_TIMEOUT=${NOTARY_TIMEOUT:-2h}   # a team's first submissions can take an hour or more
if [ -z "$APP_NOTARY_ID" ]; then
  ARCHS="arm64 x86_64" VERSION="$VERSION" ./build.sh
fi

APP="build/StorageSweep.app"
SIGNED=0
if [ "$SIGN_ID" != "-" ] && security find-identity -v -p codesigning | grep -q "$SIGN_ID"; then
  SIGNED=1
else
  echo "No Developer ID identity ($SIGN_ID): building an unsigned (ad-hoc) release."
fi

# Submits a file for notarization (or waits on an existing submission id) and fails unless
# Apple accepts it. If Apple is still working when the wait times out, it prints the id so the
# app step can be resumed with APP_NOTARY_ID (the DMG step is quick to redo from scratch).
notarize() {
  if [ -n "$2" ]; then
    echo "Waiting for Apple to finish notarization $2…"
    OUT=$(xcrun notarytool wait "$2" --keychain-profile "$NOTARY_PROFILE" --timeout "$NOTARY_TIMEOUT" --output-format json) || true
  else
    echo "Notarizing $(basename "$1") (usually minutes; a team's first submissions can take longer)…"
    OUT=$(xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --timeout "$NOTARY_TIMEOUT" --output-format json) || true
  fi
  STATUS=$(printf '%s' "$OUT" | /usr/bin/plutil -extract status raw -o - - 2>/dev/null || true)
  ID=$(printf '%s' "$OUT" | /usr/bin/plutil -extract id raw -o - - 2>/dev/null || true)
  [ -n "$ID" ] || ID=$2
  if [ "$STATUS" != "Accepted" ]; then
    echo "Notarization not accepted (status: ${STATUS:-still in progress}, id: ${ID:-none})"
    printf '%s\n' "$OUT" | /usr/bin/plutil -extract message raw -o - - 2>/dev/null || true
    case "$STATUS" in
      Invalid|Rejected) xcrun notarytool log "$ID" --keychain-profile "$NOTARY_PROFILE" ;;
      *) [ -n "$ID" ] && echo "Apple is still working on it. Resume later with: VERSION=$VERSION APP_NOTARY_ID=$ID ./release.sh" ;;
    esac
    exit 1
  fi
  echo "Notarization accepted ($ID)"
}

if [ "$SIGNED" = 1 ]; then
  if [ -n "$APP_NOTARY_ID" ]; then
    # Resuming: the app in build/ is the one Apple is notarizing, so it must not change.
    [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")" = "$VERSION" ] \
      || { echo "build/StorageSweep.app isn't version $VERSION"; exit 1; }
    codesign --verify --deep --strict "$APP"
    notarize "$APP" "$APP_NOTARY_ID"
  else
    # build.sh strips and ad-hoc signs; re-sign for distribution with the hardened runtime.
    codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
    codesign --verify --deep --strict "$APP"
    # Team-based designated requirement (not a cdhash), so macOS keeps folder permissions across updates.
    codesign -d -r- "$APP" 2>&1 | grep -q 'certificate leaf\[subject.OU\]' || { echo "Unexpected designated requirement"; exit 1; }

    ZIP="build/StorageSweep-notarize.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    notarize "$ZIP"
    rm -f "$ZIP"
  fi
  xcrun stapler staple -q "$APP"
fi

STAGE="build/release"
rm -rf "$STAGE"
mkdir -p "$STAGE" dist
ditto "$APP" "$STAGE/Storage Sweep.app"
if [ "$SIGNED" = 1 ]; then cp "assets/Read me.txt" "$STAGE/"; else cp "assets/How to open.txt" "$STAGE/"; fi
ln -s /Applications "$STAGE/Applications"
codesign --verify --deep --strict "$STAGE/Storage Sweep.app"

DMG="dist/StorageSweep.dmg"
rm -f "$DMG"
# ULMO = LZMA-compressed, read-only (macOS 10.15+): the smallest standard DMG format
hdiutil create -quiet -volname "Storage Sweep $VERSION" -srcfolder "$STAGE" -fs HFS+ -format ULMO "$DMG"
rm -rf "$STAGE"

if [ "$SIGNED" = 1 ]; then
  codesign --force --timestamp --sign "$SIGN_ID" "$DMG"
  notarize "$DMG"
  xcrun stapler staple -q "$DMG"
  # Gatekeeper must accept both the disk image and the app inside it.
  spctl -a -t open --context context:primary-signature "$DMG"
  xcrun stapler validate -q "$DMG"
  MNT=$(mktemp -d)
  hdiutil attach -nobrowse -readonly -quiet -mountpoint "$MNT" "$DMG"
  spctl -a -t exec -vv "$MNT/Storage Sweep.app" 2>&1 | grep -q "source=Notarized Developer ID" || { hdiutil detach -quiet "$MNT"; echo "App inside the DMG isn't accepted as notarized"; exit 1; }
  xcrun stapler validate -q "$MNT/Storage Sweep.app"
  hdiutil detach -quiet "$MNT"; rmdir "$MNT" 2>/dev/null || true
  echo "Signed and notarized: Gatekeeper accepts the DMG and the app."
fi

shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "Ready to share: $DMG ($(du -h "$DMG" | cut -f1)), version $VERSION, $([ "$SIGNED" = 1 ] && echo notarized || echo unsigned)"
