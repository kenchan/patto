#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID=com.github.kenchan.clipstack
IDENTITY="${CLIPSTACK_SIGN_IDENTITY:-Clipstack Dev}"
APP=build/Clipstack.app
DEST="$HOME/Applications/Clipstack.app"

swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Clipstack "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"

identities=$(security find-identity -p codesigning)
if grep -q "\"$IDENTITY\"" <<<"$identities"; then
  codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
else
  echo "warning: signing identity \"$IDENTITY\" not found; falling back to ad-hoc signing (Accessibility permission will be lost on every rebuild)" >&2
  codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
fi
codesign -d -r- "$APP" 2>&1 | grep designated || true

pkill -x Clipstack || true
while pgrep -x Clipstack >/dev/null; do sleep 0.1; done
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
echo "installed: $DEST"
