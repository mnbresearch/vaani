#!/bin/zsh
# Builds dist/Vaani.app (and dist/Vaani.zip) from source.
#   ./scripts/build-app.sh            # ad-hoc signed, for your own Mac
#   SIGN_ID="Developer ID Application: …" ./scripts/build-app.sh   # for sharing
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
swift build -c release --arch arm64
BIN=.build/release/Vaani
APP=dist/Vaani.app
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Vaani"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"

ICONSET=$(mktemp -d)/Vaani.iconset; mkdir -p "$ICONSET"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Vaani.icns"

# Sign with a fixed certificate when this Mac has one, so macOS keeps the
# Microphone and Accessibility permissions across rebuilds. Ad-hoc ("-")
# otherwise. SIGN_ID overrides both.
if [ -z "${SIGN_ID:-}" ] && security find-certificate -c "MNB Research Vaani Local Signing" >/dev/null 2>&1; then
  SIGN_ID="MNB Research Vaani Local Signing"
fi
codesign --force --options runtime --entitlements Resources/Vaani.entitlements \
  --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict "$APP"
(cd dist && ditto -c -k --keepParent Vaani.app Vaani.zip)
echo "Built $APP ($VERSION)"
