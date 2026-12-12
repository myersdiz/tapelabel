#!/bin/zsh
# Builds a signed, notarized TapeLabel for people to download, and optionally publishes it as a GitHub Release.
#
# Usage: scripts/release.sh [--publish]
#   --publish   also create the GitHub Release v<version> with the zip attached
#
# Needs, once per Mac (see "Releasing" in the README):
#   TAPELABEL_SIGN_IDENTITY   your certificate's name, e.g. "Developer ID Application: Jane Doe (AB12CD34EF)"
#   TAPELABEL_NOTARY_PROFILE  the keychain profile saved by `xcrun notarytool store-credentials` (default: tapelabel-notary)
# Nothing secret is read from or written to the repository.
set -euo pipefail
cd "${0:A:h}/.."

publish=false
for arg in "$@"; do
  case $arg in
    --publish) publish=true ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

fail() { echo "error: $*" >&2; exit 1; }
step() { echo "\n==> $*"; }

identity=${TAPELABEL_SIGN_IDENTITY:-}
profile=${TAPELABEL_NOTARY_PROFILE:-tapelabel-notary}
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
bundle_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" Resources/Info.plist)
APP=build/TapeLabel.app
ZIP=build/TapeLabel-$version.zip
TAG=v$version

# MARK: Check everything before the slow part

step "Checking setup for TapeLabel $version"
[[ -n $identity ]] || fail "Set TAPELABEL_SIGN_IDENTITY to your Developer ID Application certificate's name.
       List yours with: security find-identity -v -p codesigning"
[[ $identity == "Developer ID Application:"* ]] || fail "TAPELABEL_SIGN_IDENTITY must be a \"Developer ID Application: …\" certificate, not \"$identity\"."
security find-identity -v -p codesigning | grep -qF "\"$identity\"" \
  || fail "No certificate named \"$identity\" in your keychain. List yours with: security find-identity -v -p codesigning"
xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 \
  || fail "No working notary credentials in keychain profile \"$profile\". Save them once with:
       xcrun notarytool store-credentials $profile --apple-id <you@example.com> --team-id <TEAMID>"
[[ $bundle_id != local.* ]] || echo "warning: the bundle ID is still $bundle_id. Change it to one you own before a public release."

if $publish; then
  command -v gh >/dev/null || fail "--publish needs the GitHub CLI (gh)."
  [[ -z $(git status --porcelain) ]] || fail "--publish needs a clean working tree: commit or stash your changes first."
  [[ $(git rev-parse --abbrev-ref HEAD) == main ]] || fail "--publish releases from main. You're on $(git rev-parse --abbrev-ref HEAD)."
  git fetch -q origin main
  [[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || fail "--publish needs main to match origin/main: pull or push first."
  ! gh release view "$TAG" >/dev/null 2>&1 || fail "Release $TAG already exists. Raise CFBundleShortVersionString in Resources/Info.plist."
fi

# MARK: Build and sign

step "Building (Apple Silicon and Intel)"
scripts/build-app.sh --universal

step "Signing with $identity"
# Hardened runtime and a secure timestamp are required for notarization.
codesign --force --options runtime --timestamp --sign "$identity" "$APP"
codesign --verify --strict --verbose=2 "$APP"

# MARK: Notarize

step "Notarizing (usually a few minutes)"
submission=build/TapeLabel-$version-notarize.zip
rm -f "$submission"
ditto -c -k --keepParent "$APP" "$submission"
result=$(xcrun notarytool submit "$submission" --keychain-profile "$profile" --wait --output-format json)
rm -f "$submission"
status=$(print -r -- "$result" | plutil -extract status raw -o - - 2>/dev/null || true)
id=$(print -r -- "$result" | plutil -extract id raw -o - - 2>/dev/null || true)
if [[ $status != Accepted ]]; then
  echo "$result" >&2
  [[ -n $id ]] && xcrun notarytool log "$id" --keychain-profile "$profile" >&2 || true
  fail "Notarization finished as \"${status:-unknown}\". The log above says why."
fi

step "Stapling the ticket, so the app opens offline"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"

# MARK: Package

step "Packaging"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Ready: $PWD/$ZIP"

# MARK: Publish

if $publish; then
  step "Publishing GitHub Release $TAG"
  gh release create "$TAG" "$ZIP" --target main --title "TapeLabel $version" \
    --notes "Download **TapeLabel-$version.zip**, unzip it and move TapeLabel to Applications. Needs macOS 14 or later.

Signed with a Developer ID and notarized by Apple."
else
  echo "Not published. To publish, run: scripts/release.sh --publish"
fi
