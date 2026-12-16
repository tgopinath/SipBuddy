#!/bin/zsh
# Builds a Release SipBuddy.app and wraps it in a drag-to-install DMG plus a zip.
# Usage: ./scripts/package.sh            (signed with your "Apple Development" identity if the keychain has one,
#                                         which turns on the desktop widget; otherwise ad-hoc, without the widget)
#        SIGN_ID="Developer ID Application: Name (TEAMID)" ./scripts/package.sh   (for distribution)
#        SIGN_ID=- ./scripts/package.sh     (force ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

# The widget shares data through a team-prefixed App Group, which needs a real signing identity
# (a free Apple Development certificate is enough; no provisioning profile is involved).
if [[ -z "${SIGN_ID:-}" ]]; then
  SIGN_ID=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"/\1/p' | head -1)
  SIGN_ID="${SIGN_ID:--}"
fi
TEAM=""
if [[ "$SIGN_ID" != "-" ]]; then
  TEAM=$(security find-certificate -c "$SIGN_ID" -p | openssl x509 -noout -subject | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p')
fi
echo "Signing with: $SIGN_ID ${TEAM:+(team $TEAM)}"
DIST=dist
rm -rf build/Release-pkg "$DIST" && mkdir -p "$DIST"

xcodebuild -project SipBuddy.xcodeproj -scheme SipBuddy -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath build/Release-pkg CODE_SIGN_IDENTITY="$SIGN_ID" DEVELOPMENT_TEAM="$TEAM" ONLY_ACTIVE_ARCH=NO build | grep -E "error:|BUILD"

APP=build/Release-pkg/Build/Products/Release/SipBuddy.app
codesign --verify --deep --strict "$APP"
cp -R "$APP" "$DIST/"

ditto -c -k --keepParent "$DIST/SipBuddy.app" "$DIST/SipBuddy.zip"

STAGE=$(mktemp -d)
cp -R "$DIST/SipBuddy.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
for i in 1 2 3; do hdiutil create -volname SipBuddy -srcfolder "$STAGE" -ov -fs HFS+ -format UDZO "$DIST/SipBuddy.dmg" >/dev/null && break; sleep 2; done
rm -rf "$STAGE"

echo "Packaged:"
ls -lh "$DIST"
