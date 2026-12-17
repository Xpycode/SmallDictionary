#!/usr/bin/env bash
#
# release.sh — build, sign, notarize, staple, and package æsh as a DMG.
#
# SmallDictionary ships as a Developer ID, non-sandboxed, Hardened-Runtime agent
# app (LSUIElement). Like LaunchAway, it is built from the command line via
# XcodeGen + xcodebuild, so this script does the whole chain:
#
#   xcodegen → archive → export (Developer ID) → re-sign .app → DMG → sign DMG
#   → notarytool submit → stapler → spctl verify
#
# House reference: Directions doc 61_distribution-notarization.md; this script is
# a trimmed port of LaunchAway's scripts/release.sh (no Sparkle appcast — v1 has
# no auto-update).
#
# Usage:
#   BUILD_NUMBER=1 scripts/release.sh 1.0.0
#   Add --skip-notarize for a signed-only artifact (still performs real signing).
#   scripts/release.sh --check-resources DIRECTORY checks a Resources folder only.
#
# One-time setup (see doc 61):
#   1. Developer ID Application cert in the *login* keychain:
#        security find-identity -v -p codesigning | grep "Developer ID Application"
#   2. notarytool credential profile (account-wide API key works for any app; the
#      keychain profile is per-Mac, so create it once per machine):
#        xcrun notarytool store-credentials "SmallDictionary" \
#          --key ~/ProgrammingProjects/99-AUTH/AuthKey_<KEY-ID>.p8 \
#          --key-id <KEY-ID> --issuer <ISSUER-ID>
#      (Or reuse an existing profile via NOTARY_PROFILE=<name>.)

set -euo pipefail

# ── Config (override via env) ───────────────────────────────────────────────
APP_NAME="æsh"
PROJECT_NAME="SmallDictionary"
SCHEME="SmallDictionary"
NOTARY_PROFILE="${NOTARY_PROFILE:-SmallDictionary}"   # notarytool keychain profile name
# Auto-detected below; override to pin a specific identity.
SIGN_IDENTITY="${SIGN_IDENTITY:-}"

# ── Paths (repo-root relative) ──────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_DIR="$REPO_ROOT/01_Project"
EXPORTS_DIR="$REPO_ROOT/04_Exports"
BUILD_DIR="$EXPORTS_DIR/.build"          # transient: archive + export workspace
ARCHIVE_PATH="$BUILD_DIR/$APP_NAME.xcarchive"

check_resources() {
  local directory="$1" name help_prefix=""
  # Xcode flattens the source Help group into Contents/Resources.
  if [[ "$directory" -ef "$PROJECT_DIR/$PROJECT_NAME/Resources" ]]; then help_prefix="Help/"; fi
  for name in Dictionary.sqlite3 WordInfo.sqlite3 WordInfoCredits.txt appHELP-LICENSE.txt \
      "${help_prefix}"help-{manifest.json,lookup.md,commands.md,settings.md,recovery.md}; do
    if [[ ! -f "$directory/$name" || ! -s "$directory/$name" || ! -r "$directory/$name" ]]; then
      echo "Missing, empty or unreadable resource: $directory/$name" >&2
      return 1
    fi
  done
}

if [[ "${1:-}" == --check-resources ]]; then
  [[ $# -eq 2 && -n "$2" ]] || { echo "Expected a Resources directory" >&2; exit 2; }
  check_resources "$2"
  exit 0
fi

# ── Args ────────────────────────────────────────────────────────────────────
VERSION=""
BUILD_NUMBER="${BUILD_NUMBER:-}"
SKIP_NOTARIZE=0
for arg in "$@"; do
  case "$arg" in
    --skip-notarize) SKIP_NOTARIZE=1 ;;
    -*)              echo "Unknown flag: $arg" >&2; exit 2 ;;
    *)               VERSION="$arg" ;;
  esac
done

# ── Pretty logging ──────────────────────────────────────────────────────────
b() { printf '\033[1;36m▸ %s\033[0m\n' "$*"; }      # step header
ok() { printf '\033[1;32m✓ %s\033[0m\n' "$*"; }
die() { printf '\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || die "Pass an explicit numeric release version"
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || die "Set BUILD_NUMBER to a positive integer"

# ── Preflight ───────────────────────────────────────────────────────────────
b "Preflight checks"
check_resources "$PROJECT_DIR/$PROJECT_NAME/Resources"

command -v xcodegen >/dev/null || die "xcodegen not found (brew install xcodegen)"
command -v xcodebuild >/dev/null || die "xcodebuild not found (install Xcode)"

# Resolve the signing identity from the keychain if not pinned. Use the cert's
# SHA-1 hash, NOT its display name: the name here is "GREGOR MÜLLER" and the raw
# `codesign --sign` CLI fails to match the non-ASCII "Ü" (NFC/NFD normalization
# mismatch — "no identity found"), even though xcodebuild matches it fine. The
# hash is pure ASCII and accepted by both tools, so it's unambiguous.
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning \
    | grep "Developer ID Application" | head -1 \
    | awk '{print $2}')" || true
fi
[[ -n "$SIGN_IDENTITY" ]] || die "No 'Developer ID Application' identity in keychain. See doc 61, one-time setup step 1."
ok "Signing identity: $SIGN_IDENTITY"

if [[ "$SKIP_NOTARIZE" -eq 0 ]]; then
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
    || die "notarytool profile '$NOTARY_PROFILE' not found. See doc 61, one-time setup step 2 (or set NOTARY_PROFILE)."
  ok "notarytool profile: $NOTARY_PROFILE"
fi

# ── Regenerate the Xcode project (project.yml is the source of truth) ────────
b "Regenerating Xcode project from project.yml"
( cd "$PROJECT_DIR" && xcodegen generate )
ok "xcodegen generate"

DMG_PATH="$EXPORTS_DIR/$APP_NAME-$VERSION.dmg"
b "Releasing $APP_NAME $VERSION"

# ── Clean + archive ──────────────────────────────────────────────────────────
b "Archiving (Release, Developer ID, Hardened Runtime)"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
xcodebuild archive \
  -project "$PROJECT_DIR/$PROJECT_NAME.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE_PATH" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
  DEVELOPMENT_TEAM=FDMSRXXN73 \
  OTHER_CODE_SIGN_FLAGS="--timestamp" \
  > "$BUILD_DIR/archive.log" 2>&1 || die "Archive failed; see $BUILD_DIR/archive.log"
[[ -d "$ARCHIVE_PATH" ]] || die "Archive failed"
ok "Archived"

# ── Export the .app with a Developer ID export plist ─────────────────────────
b "Exporting Developer ID .app"
EXPORT_PLIST="$BUILD_DIR/ExportOptions.plist"
cat > "$EXPORT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>FDMSRXXN73</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict>
</plist>
PLIST

EXPORT_DIR="$BUILD_DIR/export"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  > "$BUILD_DIR/export.log" 2>&1 || die "Export failed; see $BUILD_DIR/export.log"

APP="$EXPORT_DIR/$APP_NAME.app"
[[ -d "$APP" ]] || die "Export failed — no $APP_NAME.app produced"

check_resources "$APP/Contents/Resources"
ok "Exported $APP"

# ── Re-sign: guarantee Hardened Runtime flag + trusted timestamp ─────────────
# -exportArchive normally signs correctly, but re-sign explicitly so the Hardened
# Runtime flag and a trusted timestamp are guaranteed before notarizing. (No
# embedded frameworks in v1, so there is nothing nested to sign inside-out.)
b "Verifying / hardening the .app signature"
codesign --force --options runtime --timestamp \
  --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
# Assert the Hardened-Runtime flag, robustly. A binary just re-signed in place can
# trip a kernel code-signing cache quirk where `codesign -d` returns ESRCH ("No such
# process") despite a fully valid signature. We dodge it by reading the flag off a
# FRESH whole-bundle copy, and retry a few times to ride through the transient error.
# A genuinely missing flag would still yield a `flags=` line (without `runtime`), so
# this only papers over the false negative — not a real signing failure. (The shipped
# DMG is itself a fresh copy, so the artifact is never affected.)
HR_OK=0
for _ in 1 2 3 4; do
  HR_TMP="$(mktemp -d)"
  cp -R "$APP" "$HR_TMP/app"
  HR_OUT="$(codesign -dvv "$HR_TMP/app" 2>&1 || true)"
  rm -rf "$HR_TMP"
  if grep -q 'flags=.*runtime' <<<"$HR_OUT"; then HR_OK=1; break; fi
  if grep -q 'flags=' <<<"$HR_OUT"; then break; fi   # real flags line, no runtime → fail out
  sleep 1                                            # ESRCH false negative → retry
done
[[ "$HR_OK" -eq 1 ]] || die "Hardened Runtime flag missing on the signed app"
ok "App signed with Hardened Runtime + timestamp"

# ── Build the DMG (drag-to-Applications layout) ──────────────────────────────
b "Building DMG"
mkdir -p "$EXPORTS_DIR"
[[ ! -e "$DMG_PATH" ]] || die "Refusing to overwrite an existing release artifact"
STAGING="$(mktemp -d)"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$STAGING" \
  -ov -format UDZO "$DMG_PATH" >/dev/null
rm -rf "$STAGING"
ok "DMG: $DMG_PATH"

# ── Sign the DMG with Developer ID ───────────────────────────────────────────
b "Signing DMG"
codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
ok "DMG signed"

if [[ "$SKIP_NOTARIZE" -eq 1 ]]; then
  ok "Done (--skip-notarize): signed DMG at $DMG_PATH (NOT notarized — will be Gatekeeper-blocked on other Macs)"
  exit 0
fi

# ── Notarize (waits for Apple's verdict) ─────────────────────────────────────
b "Submitting to notarytool (this can take a few minutes)…"
xcrun notarytool submit "$DMG_PATH" \
  --keychain-profile "$NOTARY_PROFILE" --wait \
  || die "Notarization failed — run: xcrun notarytool log <submission-id> --keychain-profile $NOTARY_PROFILE"
ok "Notarization accepted"

# ── Staple the ticket onto the DMG ───────────────────────────────────────────
b "Stapling"
xcrun stapler staple "$DMG_PATH"
ok "Stapled"

# ── Verify Gatekeeper sees it as notarized ───────────────────────────────────
b "Gatekeeper verification"
spctl -a -vvv -t open --context context:primary-signature "$DMG_PATH" \
  || die "spctl rejected the DMG"
ok "Gatekeeper: accepted / Notarized Developer ID"

echo
ok "Release artifact ready: $DMG_PATH"
echo "  Notarized + stapled, signed under Developer ID. Distribute this DMG."
