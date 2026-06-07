#!/usr/bin/env bash
# vc_terminal release pipeline:
#   cargo release build -> vc_terminal.app -> sign -> notarize -> DMG -> install.
#
# Credentials:
#   signing identity: $KEYS/signing-identity.txt, default $HOME/.keys
#   notary: NOTARY_PROFILE keychain profile, or $KEYS/.notary.env fallback

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="${DIST_DIR:-$REPO_ROOT/dist}"
APP_NAME="vc_terminal"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_DIR="${DMG_DIR:-$HOME/Libraxis/vc-runtime/releases/dmg}"
DMG_PATH="${DMG_PATH:-$DMG_DIR/$APP_NAME.dmg}"
KEYS="${KEYS:-$HOME/.keys}"
NOTARY_ENV="$KEYS/.notary.env"
SIGNING_IDENTITY_FILE="$KEYS/signing-identity.txt"
ENTITLEMENTS="$REPO_ROOT/ci/macos-entitlement.plist"
DO_NOTARIZE=1
DO_INSTALL=0
DO_CLEAN=0
DO_BUILD=1

for arg in "$@"; do
  case "$arg" in
    --no-notarize) DO_NOTARIZE=0 ;;
    --install) DO_INSTALL=1 ;;
    --clean) DO_CLEAN=1 ;;
    --skip-build) DO_BUILD=0 ;;
    -h|--help)
      sed -n '1,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "Unknown arg: $arg" >&2; exit 2 ;;
  esac
done

log() { printf "\033[36m[vc_terminal]\033[0m %s\n" "$*"; }
ok() { printf "\033[32m[ ok ]\033[0m %s\n" "$*"; }
warn() { printf "\033[33m[warn]\033[0m %s\n" "$*" >&2; }
die() { printf "\033[31m[fail]\033[0m %s\n" "$*" >&2; exit 1; }

plist_set_string() {
  local plist="$1" key="$2" value="$3"
  /usr/libexec/PlistBuddy -c "Set :$key $value" "$plist" >/dev/null 2>&1 \
    || /usr/libexec/PlistBuddy -c "Add :$key string $value" "$plist" >/dev/null
}

notary_submit() {
  local artifact="$1" log_path="$2"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$artifact" \
      --keychain-profile "$NOTARY_PROFILE" \
      --wait \
      --timeout 30m 2>&1 | tee "$log_path"
  else
    [[ -f "$NOTARY_ENV" ]] || die "NOTARY_PROFILE unset and $NOTARY_ENV missing"
    # shellcheck disable=SC1090
    source "$NOTARY_ENV"
    : "${NOTARY_APPLE_ID:?NOTARY_APPLE_ID missing}"
    : "${NOTARY_TEAM_ID:?NOTARY_TEAM_ID missing}"
    : "${NOTARY_PASSWORD:?NOTARY_PASSWORD missing}"
    xcrun notarytool submit "$artifact" \
      --apple-id "$NOTARY_APPLE_ID" \
      --team-id "$NOTARY_TEAM_ID" \
      --password "$NOTARY_PASSWORD" \
      --wait \
      --timeout 30m 2>&1 | tee "$log_path"
  fi
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "$1 missing"
}

log "Pre-flight checks"
[[ "$(uname -s)" == "Darwin" ]] || die "macOS release pipeline must run on Darwin"
require_cmd cargo
require_cmd codesign
require_cmd hdiutil
require_cmd xcrun
require_cmd tic
[[ -f "$REPO_ROOT/assets/macos/WezTerm.app/Contents/Info.plist" ]] || die "macOS bundle skeleton missing"
[[ -f "$REPO_ROOT/assets/macos/WezTerm.app/Contents/Resources/terminal.icns" ]] || die "terminal.icns missing; run make icons"
[[ -f "$ENTITLEMENTS" ]] || die "entitlements missing at $ENTITLEMENTS"
[[ -f "$SIGNING_IDENTITY_FILE" ]] || die "signing identity missing at $SIGNING_IDENTITY_FILE"
SIGNING_IDENTITY="$(head -n1 "$SIGNING_IDENTITY_FILE" | sed -e 's/[[:space:]]*$//')"
[[ -n "$SIGNING_IDENTITY" ]] || die "signing identity is empty"
security find-identity -v -p codesigning | grep -q "$SIGNING_IDENTITY" \
  || die "signing identity not present in keychain"
ok "signing identity present"

if (( DO_CLEAN )); then
  log "Cleaning $DIST_DIR"
  rm -rf "$DIST_DIR"
fi
mkdir -p "$DIST_DIR" "$DMG_DIR"

if (( DO_BUILD )); then
  log "Building release binaries"
  cargo build --release -p wezterm -p wezterm-gui -p wezterm-mux-server -p strip-ansi-escapes
fi

log "Laying out $APP_NAME.app"
rm -rf "$APP_BUNDLE"
cp -R "$REPO_ROOT/assets/macos/WezTerm.app" "$APP_BUNDLE"
rm -f "$APP_BUNDLE"/*.dylib
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp -R "$REPO_ROOT/assets/shell-integration/." "$APP_BUNDLE/Contents/Resources/"
cp -R "$REPO_ROOT/assets/shell-completion" "$APP_BUNDLE/Contents/Resources/"
cp -R "$REPO_ROOT/assets/vc_terminal" "$APP_BUNDLE/Contents/Resources/"
cp "$REPO_ROOT/config/wezterm/runtime_bridge.lua" "$APP_BUNDLE/Contents/Resources/vc_terminal/"
cp "$REPO_ROOT/config/wezterm/command_surface.lua" "$APP_BUNDLE/Contents/Resources/vc_terminal/"
chmod +x "$APP_BUNDLE/Contents/Resources/vc_terminal/vc-terminal-runtime"
tic -xe wezterm -o "$APP_BUNDLE/Contents/Resources/terminfo" "$REPO_ROOT/termwiz/data/wezterm.terminfo"

for bin in wezterm wezterm-gui wezterm-mux-server strip-ansi-escapes; do
  src="$REPO_ROOT/target/release/$bin"
  [[ -x "$src" ]] || die "missing release binary $src"
  cp "$src" "$APP_BUNDLE/Contents/MacOS/$bin"
done

APP_VERSION="$(git -C "$REPO_ROOT" -c core.abbrev=8 show -s --format=%cd-%h --date=format:%Y%m%d-%H%M%S)"
BUILD_NUMBER="$(git -C "$REPO_ROOT" rev-list --count HEAD)"
COMMIT_FULL="$(git -C "$REPO_ROOT" rev-parse HEAD)"
BUILD_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
plist="$APP_BUNDLE/Contents/Info.plist"
plist_set_string "$plist" CFBundleName "$APP_NAME"
plist_set_string "$plist" CFBundleDisplayName "$APP_NAME"
plist_set_string "$plist" CFBundleIdentifier "io.vetcoders.vc-terminal"
plist_set_string "$plist" CFBundleShortVersionString "$APP_VERSION"
plist_set_string "$plist" CFBundleVersion "$BUILD_NUMBER"
plist_set_string "$plist" CFBundleGetInfoString "vc_terminal - Vibecrafted. - Agentic Terminal."
plist_set_string "$plist" VCTerminalBuildCommit "$COMMIT_FULL"
plist_set_string "$plist" VCTerminalBuildDate "$BUILD_DATE"
ok "bundle: $APP_BUNDLE"

log "Signing executables and app"
find "$APP_BUNDLE/Contents/MacOS" -type f -perm -111 -print0 |
  while IFS= read -r -d '' file; do
    codesign --force \
      --options runtime \
      --entitlements "$ENTITLEMENTS" \
      --sign "$SIGNING_IDENTITY" \
      --timestamp \
      "$file"
  done
codesign --force \
  --options runtime \
  --entitlements "$ENTITLEMENTS" \
  --sign "$SIGNING_IDENTITY" \
  --timestamp \
  "$APP_BUNDLE"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE" 2>&1 | tail -5
ok "signed app"

if (( DO_NOTARIZE )); then
  log "Notarizing app"
  APP_ZIP="$DIST_DIR/$APP_NAME.app.zip"
  rm -f "$APP_ZIP"
  /usr/bin/ditto -c -k --keepParent "$APP_BUNDLE" "$APP_ZIP"
  notary_submit "$APP_ZIP" "$DIST_DIR/notary-app.log"
  grep -q "status: Accepted" "$DIST_DIR/notary-app.log" || die "app notarization failed"
  rm -f "$APP_ZIP"
  xcrun stapler staple "$APP_BUNDLE"
  xcrun stapler validate "$APP_BUNDLE" 2>&1 | tail -3
  ok "notarized app"
else
  warn "Skipping app notarization"
fi

log "Creating DMG at $DMG_PATH"
rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$APP_BUNDLE" \
  -ov \
  -format UDZO \
  "$DMG_PATH" 2>&1 | tail -3
codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG_PATH"
codesign --verify --verbose=2 "$DMG_PATH" 2>&1 | tail -3

if (( DO_NOTARIZE )); then
  log "Notarizing DMG"
  notary_submit "$DMG_PATH" "$DIST_DIR/notary-dmg.log"
  grep -q "status: Accepted" "$DIST_DIR/notary-dmg.log" || die "DMG notarization failed"
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH" 2>&1 | tail -3
  ok "notarized DMG"
else
  warn "Skipping DMG notarization"
fi

if (( DO_INSTALL )); then
  log "Installing $APP_NAME.app into /Applications"
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_BUNDLE" /Applications/
  ok "installed /Applications/$APP_NAME.app"
fi

spctl --assess --type execute --verbose "$APP_BUNDLE" 2>&1 | tail -3 || warn "app spctl assessment did not pass"
spctl --assess --type open --context context:primary-signature "$DMG_PATH" 2>&1 | tail -3 || warn "DMG spctl assessment did not pass"

ok "release complete"
printf "App: %s\nDMG: %s\n" "$APP_BUNDLE" "$DMG_PATH"
