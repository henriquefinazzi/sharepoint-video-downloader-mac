#!/bin/zsh
# Builds the universal (Apple silicon + Intel) release app and packs it in a DMG.
#
# Two modes:
#   - Signed (default when a "Developer ID Application" certificate is in the keychain):
#     signs with Developer ID + hardened runtime, notarizes with Apple and staples the
#     ticket to both the app and the DMG. Users install it like any other Mac app, and
#     Safari loads the extension without "Allow unsigned extensions".
#     Needs a notarytool keychain profile (default name: spvd-notary), created once with:
#       xcrun notarytool store-credentials spvd-notary --apple-id <id> --team-id <TEAM>
#   - Unsigned (SPVD_UNSIGNED=1, or no Developer ID certificate): ad-hoc signature.
#     Users must allow it in Gatekeeper and enable "Allow unsigned extensions" in Safari.
#
# Usage: ./scripts/make-dmg.sh [output-dir]   (default: ./dist)
# Env:   SPVD_UNSIGNED=1, SPVD_NOTARY_PROFILE=<name>, SPVD_RELEASE_BUNDLE_PREFIX=<prefix>
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
OUT_DIR="${1:-$PROJECT_DIR/dist}"
APP_NAME="SharePoint Video Downloader"
VERSION="$(awk -F'"' '/MARKETING_VERSION/ {print $2; exit}' "$PROJECT_DIR/project.yml")"
NOTARY_PROFILE="${SPVD_NOTARY_PROFILE:-spvd-notary}"
BUILD_DIR="$(mktemp -d -t spvd-dmg)"   # outside OneDrive: sync attributes break code signing
STAGE="$BUILD_DIR/stage"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

say() { print -P "%F{cyan}==>%f $*" >&2; }
die() { print -P "%F{red}Error:%f $*" >&2; exit 1; }

cleanup() {
  local built="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
  # Keep Safari from registering the temporary build copies.
  [[ -d "$built" ]] && "$LSREGISTER" -u "$built" 2>/dev/null || true
  [[ -d "$STAGE/$APP_NAME.app" ]] && "$LSREGISTER" -u "$STAGE/$APP_NAME.app" 2>/dev/null || true
  rm -rf "$BUILD_DIR"
}
trap cleanup EXIT

# --- Choose signing mode -------------------------------------------------------------
identity=""
team=""
if [[ "${SPVD_UNSIGNED:-0}" != 1 ]]; then
  identity="$(security find-identity -v -p codesigning \
    | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
  team="$(print -r -- "$identity" | sed -n 's/.*(\([A-Z0-9]*\))$/\1/p')"
fi

if [[ -n "$identity" ]]; then
  say "Signing with: $identity"
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
    || die "No notarization profile \"$NOTARY_PROFILE\". Create it once with:
       xcrun notarytool store-credentials $NOTARY_PROFILE --apple-id <your Apple ID> --team-id $team"
  signing_args=(
    CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$identity" DEVELOPMENT_TEAM="$team"
    PROVISIONING_PROFILE_SPECIFIER= ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS=--timestamp
  )
  readme="$PROJECT_DIR/packaging/LEIA-ME.txt"
else
  say "No Developer ID certificate (or SPVD_UNSIGNED=1): building an unsigned (ad-hoc) DMG"
  signing_args=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER=)
  readme="$PROJECT_DIR/packaging/LEIA-ME-unsigned.txt"
fi

# --- Build ---------------------------------------------------------------------------
cd "$PROJECT_DIR"
swift scripts/make-icons.swift . >/dev/null
xcodegen generate --quiet

say "Building $APP_NAME $VERSION…"
xcodebuild -project SPVideoDownloader.xcodeproj -scheme SPVideoDownloader -configuration Release \
  -derivedDataPath "$BUILD_DIR" -quiet \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  "${signing_args[@]}" \
  SPVD_BUNDLE_PREFIX="${SPVD_RELEASE_BUNDLE_PREFIX:-com.henriquefinazzi}" \
  DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=non-global \
  COPY_PHASE_STRIP=YES CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  build 2> >(grep -vE "CoreSimulator|DVTErrorPresenter|Simulator device|IDERunDestination|appintentsmetadata" >&2)

APP="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
codesign --verify --deep --strict "$APP"

for bundle in "$APP" "$APP/Contents/PlugIns/"*.appex; do
  built="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$bundle/Contents/Info.plist")"
  [[ "$built" == "$VERSION" ]] || die "$(basename "$bundle") reports version $built, expected $VERSION."
done

# --- Release checks --------------------------------------------------------------------
# Refuse to ship anything that reveals the build machine: debug symbols carry
# absolute source paths (user name, folder layout), and get-task-allow lets a
# debugger attach (and would also fail notarization).
# (Each tool's output is captured before grepping: with pipefail, `cmd | grep -q`
# can report failure when grep exits early, which would make these checks lie.)
binaries=("$APP/Contents/MacOS/"* "$APP/Contents/PlugIns/"*.appex/Contents/MacOS/*)
for bin in "${binaries[@]}"; do
  symbols="$(nm -a "$bin" 2>/dev/null || true)"
  text="$(strings -a "$bin" || true)"
  if grep -qE "$HOME|/Users/|/var/folders/" <<<"$symbols" || grep -qE "$HOME|/var/folders/" <<<"$text"; then
    die "$bin still contains local build paths."
  fi
done
for bundle in "$APP" "$APP/Contents/PlugIns/"*.appex; do
  entitlements="$(codesign -d --entitlements - "$bundle" 2>&1 || true)"
  grep -q get-task-allow <<<"$entitlements" && die "$bundle is signed with get-task-allow (debug entitlement)."
  if [[ -n "$identity" ]]; then
    info="$(codesign -dv "$bundle" 2>&1 || true)"
    grep -q "flags=.*runtime" <<<"$info" || die "$bundle lacks the hardened runtime."
  fi
done

# Submits a file to Apple's notary service and fails loudly with the log if rejected.
notarize() {
  local file="$1" out id
  say "Notarizing $(basename "$file") (usually a few minutes)…"
  out="$(xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait 2>&1)" || true
  print -r -- "$out" | grep -E "^\s*(id|status):" >&2
  if ! grep -q "status: Accepted" <<<"$out"; then
    id="$(print -r -- "$out" | sed -n 's/^ *id: *//p' | head -1)"
    [[ -n "$id" ]] && xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2
    die "Notarization of $(basename "$file") was not accepted."
  fi
}

if [[ -n "$identity" ]]; then
  ditto -c -k --keepParent "$APP" "$BUILD_DIR/app.zip"
  notarize "$BUILD_DIR/app.zip"
  xcrun stapler staple -q "$APP"
  spctl -a -t exec "$APP" || die "Gatekeeper rejects the notarized app."
fi

# --- DMG -------------------------------------------------------------------------------
mkdir -p "$STAGE" "$OUT_DIR"
ditto "$APP" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"
cp "$readme" "$STAGE/LEIA-ME (Read Me).txt"

DMG="$OUT_DIR/SharePointVideoDownloader-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" -quiet

if [[ -n "$identity" ]]; then
  codesign --sign "$identity" --timestamp "$DMG"
  notarize "$DMG"
  xcrun stapler staple -q "$DMG"
  spctl -a -t open --context context:primary-signature "$DMG" || die "Gatekeeper rejects the DMG."
  say "Signed, notarized and stapled."
fi

echo "$DMG"
