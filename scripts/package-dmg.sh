#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Ava"
APP_BUNDLE="$ROOT/build/${APP_NAME}.app"

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "[dmg] $APP_BUNDLE not found. Running bundle-app.sh first..."
  "$ROOT/scripts/bundle-app.sh"
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || echo "1.0.0")"
DMG_PATH="$ROOT/build/${APP_NAME}-${VERSION}.dmg"
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ava-dmg-XXXXXX")"

cleanup() {
  rm -rf "$STAGE_DIR"
}
trap cleanup EXIT

echo "[dmg] Staging $APP_BUNDLE..."
cp -R "$APP_BUNDLE" "$STAGE_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGE_DIR/Applications"

echo "[dmg] Creating $DMG_PATH..."
rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

echo "[dmg] Verifying $DMG_PATH..."
hdiutil verify "$DMG_PATH"

echo "Created DMG: $DMG_PATH"
ls -lh "$DMG_PATH"
