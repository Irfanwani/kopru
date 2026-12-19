#!/usr/bin/env bash
# Builds Köprü in Release, copies the app to build/Kopru.app, and verifies the ad-hoc signature.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(grep -E '^[[:space:]]*MARKETING_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
BUILD_NUMBER="$(grep -E '^[[:space:]]*CURRENT_PROJECT_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')"
BUILD_DIR="${BUILD_DIR:-$ROOT/build}"
DERIVED="$BUILD_DIR/DerivedData"
APP="$BUILD_DIR/Kopru.app"

if command -v xcodegen >/dev/null 2>&1; then
  echo "→ Generating Xcode project"
  xcodegen generate --spec "$ROOT/project.yml" --project "$ROOT" >/dev/null
elif [[ ! -f "$ROOT/Kopru.xcodeproj/project.pbxproj" ]]; then
  echo "✗ XcodeGen is required to generate Kopru.xcodeproj (brew install xcodegen)" >&2
  exit 1
fi

mkdir -p "$BUILD_DIR"
rm -rf "$APP"

echo "→ Building Köprü $VERSION ($BUILD_NUMBER) for macOS"
if ! xcodebuild \
  -project Kopru.xcodeproj \
  -scheme Kopru \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  build > "$BUILD_DIR/build.log" 2>&1; then
  grep -E "error:|BUILD FAILED" "$BUILD_DIR/build.log" | tail -20 >&2 || true
  echo "✗ Build failed. Full log: $BUILD_DIR/build.log" >&2
  exit 1
fi

ditto "$DERIVED/Build/Products/Release/Kopru.app" "$APP"

# The build is ad-hoc signed (CODE_SIGN_IDENTITY=-); the signature changes with every
# build, so macOS may ask for Microphone access again after an update.
if ! codesign --verify --deep --strict "$APP" >/dev/null 2>&1; then
  echo "✗ Signature verification failed" >&2
  exit 1
fi

echo "✓ Built $APP"
