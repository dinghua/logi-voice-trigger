#!/usr/bin/env bash
set -euo pipefail

KEY="right-option"
MODE="gemini"
APP_NAME="LogiVoiceTrigger"
INSTALL_DIR="$HOME/Applications"
BUNDLE_ID=""
UNIVERSAL=0
VERSION="1.0.0"

SUPPORTED_KEYS=(
  "right-option"
  "left-option"
  "right-command"
  "left-command"
  "right-shift"
  "left-shift"
  "right-control"
  "left-control"
)

usage() {
  cat <<EOF
Usage: ./build.sh [options]

Build a zero-daemon, LSBackgroundOnly macOS .app bundle for Logi Options+ "Open application".

Options:
  --key <name>         Target modifier key (default: right-option)
                       Choices: ${SUPPORTED_KEYS[*]}
  --mode <mode>        Trigger mode: gemini | double-tap | single-tap (default: gemini)
  --name <AppName>     Output .app name without extension (default: LogiVoiceTrigger)
  --install-dir <dir>  Output directory (default: \$HOME/Applications)
  --bundle-id <id>     Custom CFBundleIdentifier (default: derived from AppName)
  --universal          Build a universal macOS binary (arm64 + x86_64) via lipo
  --version <ver>      Bundle short version string (default: 1.0.0)
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --key)
      [[ $# -ge 2 ]] || { echo "Error: --key requires a value" >&2; exit 2; }
      KEY="$2"
      shift 2
      ;;
    --mode)
      [[ $# -ge 2 ]] || { echo "Error: --mode requires a value" >&2; exit 2; }
      MODE="$2"
      shift 2
      ;;
    --name)
      [[ $# -ge 2 ]] || { echo "Error: --name requires a value" >&2; exit 2; }
      APP_NAME="$2"
      shift 2
      ;;
    --install-dir)
      [[ $# -ge 2 ]] || { echo "Error: --install-dir requires a value" >&2; exit 2; }
      INSTALL_DIR="$2"
      shift 2
      ;;
    --bundle-id)
      [[ $# -ge 2 ]] || { echo "Error: --bundle-id requires a value" >&2; exit 2; }
      BUNDLE_ID="$2"
      shift 2
      ;;
    --universal)
      UNIVERSAL=1
      shift
      ;;
    --version)
      [[ $# -ge 2 ]] || { echo "Error: --version requires a value" >&2; exit 2; }
      VERSION="${2#v}"
      shift 2
      ;;
    *)
      echo "Error: unknown option '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
done

valid_key=0
for k in "${SUPPORTED_KEYS[@]}"; do
  if [[ "$k" == "$KEY" ]]; then
    valid_key=1
    break
  fi
done
if [[ "$valid_key" -ne 1 ]]; then
  echo "Error: unsupported --key '$KEY'. Choices: ${SUPPORTED_KEYS[*]}" >&2
  exit 2
fi

case "$MODE" in
  gemini|double-tap|single-tap) ;;
  *)
    echo "Error: unsupported --mode '$MODE'. Choices: gemini, double-tap, single-tap" >&2
    exit 2
    ;;
esac

if [[ -z "$BUNDLE_ID" ]]; then
  if [[ "$APP_NAME" == "LogiVoiceTrigger" ]]; then
    BUNDLE_ID="io.github.dinghua.logi-voice-trigger"
  else
    slug=$(printf '%s' "$APP_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')
    BUNDLE_ID="io.github.dinghua.logi-voice-trigger.${slug:-custom}"
  fi
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_FILE="$SCRIPT_DIR/src/main.swift"
APP_BUNDLE="$INSTALL_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
BIN_PATH="$MACOS_DIR/$APP_NAME"
PLIST_PATH="$CONTENTS_DIR/Info.plist"

mkdir -p "$MACOS_DIR"

cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSBackgroundOnly</key>
    <true/>
    <key>LSUIElement</key>
    <true/>
    <key>LVTKey</key>
    <string>${KEY}</string>
    <key>LVTMode</key>
    <string>${MODE}</string>
</dict>
</plist>
EOF

if [[ "$UNIVERSAL" -eq 1 ]]; then
  SDK_PATH="$(xcrun --show-sdk-path)"
  ARM_BIN="${BIN_PATH}.arm64"
  X86_BIN="${BIN_PATH}.x86_64"
  swiftc -O -sdk "$SDK_PATH" -target arm64-apple-macos14 "$SRC_FILE" -o "$ARM_BIN"
  swiftc -O -sdk "$SDK_PATH" -target x86_64-apple-macos14 "$SRC_FILE" -o "$X86_BIN"
  lipo -create "$ARM_BIN" "$X86_BIN" -output "$BIN_PATH"
  rm -f "$ARM_BIN" "$X86_BIN"
else
  swiftc -O "$SRC_FILE" -o "$BIN_PATH"
fi

codesign --force --deep --sign - "$APP_BUNDLE"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

cat <<EOF
Built: $APP_BUNDLE
  Key:       $KEY
  Mode:      $MODE
  Version:   $VERSION
  Universal: $UNIVERSAL
  Bundle ID: $BUNDLE_ID

Next steps:
  1. Grant Accessibility permission once:
     System Settings -> Privacy & Security -> Accessibility -> (+) -> select:
     $APP_BUNDLE
     (If rebuilding an existing app, remove '-' the old entry first, then '+' re-add it.)
  2. In Logi Options+:
     Select your mouse button -> Other actions -> Open application -> choose ${APP_NAME}.app
EOF
