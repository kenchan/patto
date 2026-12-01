#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID=com.github.kenchan.clipstack
IDENTITY="${CLIPSTACK_SIGN_IDENTITY:-Clipstack Dev}"
APP=build/Clipstack.app
DEST="$HOME/Applications/Clipstack.app"

if ! grep -q "\"$IDENTITY\"" <<<"$(security find-identity -p codesigning)"; then
  echo "error: signing identity \"$IDENTITY\" not found in the keychain; see README.md" >&2
  exit 1
fi

swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Clipstack "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"

codesign --force --options runtime --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
codesign -d -r- "$APP" 2>&1 | grep designated || true

INSTALLED_BINARY="$DEST/Contents/MacOS/Clipstack"
pkill -f "^$INSTALLED_BINARY" || true
while pgrep -f "^$INSTALLED_BINARY" >/dev/null; do sleep 0.1; done
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
echo "installed: $DEST"
