#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
APP_NAME="Eloquent"
APP_DIR="$ROOT/build/${APP_NAME}.app/Contents"

echo "==> Building ${APP_NAME} (release)..."
cd "$ROOT"
swift build -c release 2>&1

echo "==> Creating app bundle..."
rm -rf "$ROOT/build/${APP_NAME}.app"
mkdir -p "$APP_DIR/MacOS"
mkdir -p "$APP_DIR/Resources"

cp "$ROOT/.build/release/${APP_NAME}" "$APP_DIR/MacOS/"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/"

echo "==> Done!"
echo ""
echo "    $ROOT/build/${APP_NAME}.app"
echo ""
echo "    To run:  open build/${APP_NAME}.app"
echo "    Hotkey:  ⌃⇧Space  (Ctrl+Shift+Space)"
echo ""
echo "    First launch will ask for Screen Recording permission."
echo "    Grant it in System Settings → Privacy & Security → Screen Recording."
