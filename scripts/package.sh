#!/usr/bin/env bash
# Builds Köprü in Release and packages dist/Kopru-<version>.dmg with a matching .sha256 file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(grep -E '^[[:space:]]*MARKETING_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
BUILD_NUMBER="$(grep -E '^[[:space:]]*CURRENT_PROJECT_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "✗ MARKETING_VERSION in project.yml must be MAJOR.MINOR.PATCH, got '$VERSION'" >&2
  exit 1
fi

DIST="$ROOT/dist"
APP="$ROOT/build/Kopru.app"
DMG="$DIST/Kopru-$VERSION.dmg"
STAGE="$ROOT/build/dmg-stage"

echo "→ Packaging Köprü $VERSION ($BUILD_NUMBER)"
"$ROOT/scripts/build.sh"

PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
PLIST_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
if [[ "$PLIST_VERSION" != "$VERSION" || "$PLIST_BUILD" != "$BUILD_NUMBER" ]]; then
  echo "✗ Built app is $PLIST_VERSION ($PLIST_BUILD), expected $VERSION ($BUILD_NUMBER) from project.yml" >&2
  exit 1
fi

rm -rf "$STAGE" "$DMG" "$DMG.sha256"
mkdir -p "$STAGE" "$DIST"
ditto "$APP" "$STAGE/Kopru.app"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/LICENSE" "$STAGE/LICENSE.txt"
[ -f "$ROOT/README.md" ] && cp "$ROOT/README.md" "$STAGE/README.md"

# Homebrew recommends no resource forks in DMGs.
xattr -cr "$STAGE" 2>/dev/null || true
COPYFILE_DISABLE=1 hdiutil create \
  -volname "Köprü" \
  -srcfolder "$STAGE" \
  -ov -format UDZO \
  "$DMG" >/dev/null

hdiutil verify "$DMG" >/dev/null
SHA="$(shasum -a 256 "$DMG" | awk '{print $1}')"
printf '%s  %s\n' "$SHA" "$(basename "$DMG")" > "$DMG.sha256"

echo "✓ $DMG"
echo "  sha256 $SHA"
