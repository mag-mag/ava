#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Ava"
APP_BUNDLE="$ROOT/build/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

mkdir -p "$ROOT/build" "$ROOT/Resources"

# 1. Generate Liquid Glass AppIcon.icns if needed
if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
  echo "[icon] Generating Liquid Glass AppIcon.icns..."
  rm -rf "$ROOT/Resources/AppIcon.iconset"
  swift "$ROOT/scripts/generate-icon.swift" "$ROOT/Resources/AppIcon.iconset"
  iconutil -c icns "$ROOT/Resources/AppIcon.iconset" -o "$ROOT/Resources/AppIcon.icns"
  rm -rf "$ROOT/Resources/AppIcon.iconset"
fi

# 2. Build Release Swift binary
echo "[build] Compiling Ava (release, Apple Silicon)..."
(cd "$ROOT" && swift build -c release)

BIN_PATH="$(cd "$ROOT" && swift build -c release --show-bin-path)/Ava"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH"
  exit 1
fi

# 3. Assemble .app bundle
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
cp "$ROOT/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"

# Bundle default Persian + English models (plus VAD/LID/Paragrapher) into Contents/Resources/Models
BUNDLE_DEFAULT_MODELS="${BUNDLE_DEFAULT_MODELS:-1}"
if [[ "$BUNDLE_DEFAULT_MODELS" == "1" ]]; then
  if [[ -n "${AVA_MODELS_DIR:-}" ]]; then
    MODELS_SRC="$AVA_MODELS_DIR"
  elif [[ -d "$HOME/Library/Application Support/Ava/Models" ]]; then
    MODELS_SRC="$HOME/Library/Application Support/Ava/Models"
  elif [[ -d "$HOME/Library/Application Support/Nava/Models" ]]; then
    MODELS_SRC="$HOME/Library/Application Support/Nava/Models"
  else
    MODELS_SRC="$HOME/Library/Application Support/Ava/Models"
  fi
  DEFAULT_MODELS=(
    "silero_vad.onnx"
    "tinypar.tpar"
    "tinylid.bin"
    "fa.tzf"
    "en-ru-uk.tzf"
  )
  echo "[models] Bundling default Persian & English models into $RES_DIR/Models..."
  mkdir -p "$RES_DIR/Models"
  for model in "${DEFAULT_MODELS[@]}"; do
    if [[ ! -s "$MODELS_SRC/$model" ]]; then
      echo "[models] Missing $model in $MODELS_SRC — downloading..."
      "$ROOT/scripts/download-models.sh" "$MODELS_SRC"
      break
    fi
  done
  for model in "${DEFAULT_MODELS[@]}"; do
    cp "$MODELS_SRC/$model" "$RES_DIR/Models/$model"
  done
fi

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Ava</string>
    <key>CFBundleExecutable</key>
    <string>Ava</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.ava.tinyasr.mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Ava</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>Ava uses your microphone to transcribe speech completely on-device using Telegram TinyASR.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

# 4. Ad-hoc sign so macOS TCC remembers Microphone & Accessibility permissions cleanly
echo "[sign] Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built native macOS app: $APP_BUNDLE"
