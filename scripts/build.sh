#!/usr/bin/env bash
# Builds Köprü in Release, verifies the signature, and packages dist/Kopru.app,
# dist/Kopru-<version>.zip and dist/Kopru-<version>.dmg.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Kopru/Resources/Info.plist 2>/dev/null || echo 1.0.0)"
# MARKETING_VERSION in project.yml is the source of truth for the built app.
VERSION="$(grep -E '^\s*MARKETING_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
DERIVED="$ROOT/build/DerivedData"
DIST="$ROOT/dist"
APP="$DERIVED/Build/Products/Release/Kopru.app"

echo "==> Building Köprü $VERSION (Release)…"
xcodebuild \
  -project Kopru.xcodeproj \
  -scheme Kopru \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  build > "$ROOT/build/release-build.log" 2>&1 || {
    grep -E "error:|BUILD FAILED" "$ROOT/build/release-build.log" | tail -20
    echo "Release build failed. Full log: $ROOT/build/release-build.log"
    exit 1
  }
echo "    Build succeeded."

rm -rf "$DIST"
mkdir -p "$DIST"
ditto "$APP" "$DIST/Kopru.app"

echo "==> Verifying signature…"
codesign --verify --deep --strict --verbose=1 "$DIST/Kopru.app" 2>&1 | sed 's/^/    /'

echo "==> Creating zip…"
ditto -c -k --keepParent "$DIST/Kopru.app" "$DIST/Kopru-$VERSION.zip"

echo "==> Creating dmg…"
STAGE="$(mktemp -d)"
cp -R "$DIST/Kopru.app" "$STAGE/Kopru.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "Köprü" -srcfolder "$STAGE" -ov -format UDZO "$DIST/Kopru-$VERSION.dmg"
rm -rf "$STAGE"

echo "==> Done"
ls -lh "$DIST" | sed 's/^/    /'
