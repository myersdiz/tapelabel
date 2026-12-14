#!/bin/zsh
# Builds build/TapeLabel.app (release, ad-hoc signed).
# Usage: scripts/build-app.sh [--install] [--universal]
#   --install    also copy it to /Applications
#   --universal  build for Apple Silicon and Intel (used by scripts/release.sh)
set -euo pipefail
cd "${0:A:h}/.."

install=false
arch_flags=()
for arg in "$@"; do
  case $arg in
    --install) install=true ;;
    --universal) arch_flags=(--arch arm64 --arch x86_64) ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

swift build -c release --product TapeLabel $arch_flags
BIN="$(swift build -c release $arch_flags --show-bin-path)/TapeLabel"

APP=build/TapeLabel.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TapeLabel"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/Fonts "$APP/Contents/Resources/"
# The kit's resources (its own Symbols). SymbolCatalog looks for them here, not in the .app's root.
cp -R "$(dirname "$BIN")/TapeLabel_LetraTagKit.bundle" "$APP/Contents/Resources/"

# Ad-hoc signature: enough for macOS to show the Bluetooth permission prompt and remember the answer.
# scripts/release.sh replaces it with a Developer ID signature.
codesign --force --deep --sign - "$APP"
echo "Built $PWD/$APP ($(lipo -archs "$APP/Contents/MacOS/TapeLabel"))"

if $install; then
  rm -rf /Applications/TapeLabel.app
  cp -R "$APP" /Applications/
  echo "Installed /Applications/TapeLabel.app"
fi
