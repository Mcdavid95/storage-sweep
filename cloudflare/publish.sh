#!/bin/sh
# Uploads dist/StorageSweep.dmg to R2 as the new latest version.
#   VERSION=1.1 ./release.sh && VERSION=1.1 ./cloudflare/publish.sh
set -e
cd "$(dirname "$0")"

VERSION=${VERSION:?set VERSION, e.g. VERSION=1.1}
DMG=../dist/StorageSweep.dmg
BUCKET=unclejabs-downloads
[ -f "$DMG" ] || { echo "Build first: VERSION=$VERSION ./release.sh"; exit 1; }

npx --yes wrangler@4 r2 object put "$BUCKET/storage-sweep/$VERSION/StorageSweep.dmg" \
  --file "$DMG" --content-type application/x-apple-diskimage --remote
LATEST=$(mktemp)
printf '%s' "$VERSION" > "$LATEST"
npx --yes wrangler@4 r2 object put "$BUCKET/storage-sweep/latest" \
  --file "$LATEST" --content-type text/plain --remote
rm -f "$LATEST"
echo "Live: https://downloads.unclejabs.com/storage-sweep (version $VERSION)"
