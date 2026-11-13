#!/bin/sh
# Uploads dist/StorageSweep.dmg to R2 as the new latest version, with a signed update manifest.
#   VERSION=1.1 ./release.sh
#   VERSION=1.1 NOTES="What's new in 1.1" ./cloudflare/publish.sh
# Order matters: DMG, then release.json, then the `latest` pointer, so clients never see a
# manifest for a file that isn't there yet.
set -e
cd "$(dirname "$0")"

VERSION=${VERSION:?set VERSION, e.g. VERSION=1.1}
NOTES=${NOTES:-}
KEY=${UPDATE_KEY:-$HOME/.config/storage-sweep/update-signing.key}
DMG=../dist/StorageSweep.dmg
BUCKET=unclejabs-downloads
WHERE=${WHERE:---remote}     # WHERE=--local publishes to `wrangler dev` state for testing
BASE=${BASE:-https://downloads.unclejabs.com}   # where the manifest tells the app to download from
[ -f "$DMG" ] || { echo "Build first: VERSION=$VERSION ./release.sh"; exit 1; }
[ -f "$KEY" ] || { echo "Missing signing key at $KEY (see tools/update-key.swift)"; exit 1; }

# The DMG must contain the version we're about to announce.
MNT=$(mktemp -d)
hdiutil attach -nobrowse -readonly -quiet -mountpoint "$MNT" "$DMG"
BUILT=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$MNT/Storage Sweep.app/Contents/Info.plist" || true)
hdiutil detach -quiet "$MNT"; rmdir "$MNT" 2>/dev/null || true
[ "$BUILT" = "$VERSION" ] || { echo "dist/StorageSweep.dmg contains version '$BUILT', not $VERSION. Rebuild with VERSION=$VERSION ./release.sh"; exit 1; }
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
SIZE=$(stat -f %z "$DMG")
SIG=$(swift ../tools/update-key.swift sign "$KEY" "storage-sweep|$VERSION|$SHA")

MANIFEST=$(mktemp)
VERSION="$VERSION" SHA="$SHA" SIZE="$SIZE" SIG="$SIG" NOTES="$NOTES" BASE="$BASE" node -e '
  const e = process.env;
  process.stdout.write(JSON.stringify({
    app: "storage-sweep", version: e.VERSION, size: Number(e.SIZE), sha256: e.SHA, signature: e.SIG,
    minimumSystemVersion: "14.0", notes: e.NOTES, published: new Date().toISOString(),
    url: `${e.BASE}/storage-sweep?v=${e.VERSION}&src=update`,
  }, null, 2));' > "$MANIFEST"

npx --yes wrangler@4 r2 object put "$BUCKET/storage-sweep/$VERSION/StorageSweep.dmg" \
  --file "$DMG" --content-type application/x-apple-diskimage $WHERE
npx --yes wrangler@4 r2 object put "$BUCKET/storage-sweep/$VERSION/release.json" \
  --file "$MANIFEST" --content-type application/json $WHERE
LATEST=$(mktemp)
printf '%s' "$VERSION" > "$LATEST"
npx --yes wrangler@4 r2 object put "$BUCKET/storage-sweep/latest" \
  --file "$LATEST" --content-type text/plain $WHERE
rm -f "$LATEST" "$MANIFEST"
echo "Published $VERSION ($WHERE), sha256 $SHA"
