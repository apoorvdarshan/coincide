#!/bin/bash
# Builds Coincide for release: a universal app signed with Developer ID, packed in a DMG,
# notarized by Apple and stapled. The result is dist/Coincide-<version>.dmg.
#
# Needs: a "Developer ID Application" certificate in the keychain, and for notarization
#   NOTARY_PROFILE   notarytool keychain profile, or use all three variables below
#   ASC_KEY_PATH   path to an App Store Connect API key (.p8)
#   ASC_KEY_ID     its key ID
#   ASC_ISSUER_ID  the issuer ID
# Set NOTARIZE=0 to skip notarization (the DMG will then be blocked by Gatekeeper on other Macs).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(sed -n 's/^MARKETING_VERSION = //p' Config/Shared.xcconfig)"
IDENTITY="${DEVELOPER_ID_APPLICATION:-Developer ID Application}"
DERIVED="${DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/coincide-mac-release}"
DIST="${1:-dist}"
mkdir -p "$DIST"
DMG="$DIST/Coincide-$VERSION.dmg"

if [[ $# -gt 0 && -e "$DMG" ]]; then
  echo "Refusing to overwrite $DMG" >&2
  exit 1
fi

echo "==> Building Coincide $VERSION"
xcodebuild -project Coincide.xcodeproj -scheme Coincide -configuration Release \
  -derivedDataPath "$DERIVED" -destination "generic/platform=macOS" \
  ONLY_ACTIVE_ARCH=NO COINCIDE_SIGN_IDENTITY="$IDENTITY" \
  OTHER_CODE_SIGN_FLAGS="--timestamp" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  build > "$DIST/build.log" 2>&1 || { grep -E "error:|BUILD FAILED" "$DIST/build.log" >&2; echo "Build failed. Nothing was packed." >&2; exit 1; }
grep -E "warning: .*deprecated|BUILD SUCCEEDED" "$DIST/build.log" || true
rm -f "$DIST/build.log"

APP="$DERIVED/Build/Products/Release/Coincide.app"
test -d "$APP" || { echo "Build failed: $APP is missing" >&2; exit 1; }
# A failed build once left the previous version's app here, and it was packed under the new name.
BUILT="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
test "$BUILT" = "$VERSION" || { echo "Built app is $BUILT, not $VERSION. Nothing was packed." >&2; exit 1; }
codesign --verify --deep --strict "$APP"
EXT="$APP/Contents/PlugIns/CoincideMailExtension.appex"
test "$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$EXT/Contents/Info.plist")" = "$VERSION"
for arch in arm64 x86_64; do
  lipo "$APP/Contents/MacOS/Coincide" -verify_arch "$arch"
  lipo "$EXT/Contents/MacOS/CoincideMailExtension" -verify_arch "$arch"
done
if [[ $# -gt 0 ]]; then
  codesign --verify --strict -R '=anchor apple generic and certificate leaf[subject.OU] = "23RV7FYH36" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$APP"
fi

echo "==> Packing $DMG"
STAGE=$(mktemp -d "$DIST/stage.XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Coincide.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Coincide" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
codesign --force --sign "$IDENTITY" --timestamp "$DMG"

if [ "${NOTARIZE:-1}" = "1" ]; then
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    auth=(--keychain-profile "$NOTARY_PROFILE")
  else
    auth=(--key "${ASC_KEY_PATH:?}" --key-id "${ASC_KEY_ID:?}" --issuer "${ASC_ISSUER_ID:?}")
  fi
  echo "==> Notarizing"
  xcrun notarytool submit "$DMG" "${auth[@]}" --wait
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
fi

shasum -a 256 "$DMG"
