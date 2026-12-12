#!/bin/zsh
# Builds build/TapeLabel.app (release, ad-hoc signed). Usage: scripts/build-app.sh [--install]
set -euo pipefail
cd "${0:A:h}/.."

swift build -c release --product TapeLabel
BIN="$(swift build -c release --show-bin-path)/TapeLabel"

APP=build/TapeLabel.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TapeLabel"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/Fonts "$APP/Contents/Resources/"

# Ad-hoc signature: enough for macOS to show the Bluetooth permission prompt and remember the answer.
codesign --force --deep --sign - "$APP"
echo "Built $PWD/$APP"

if [[ "${1:-}" == "--install" ]]; then
  rm -rf /Applications/TapeLabel.app
  cp -R "$APP" /Applications/
  echo "Installed /Applications/TapeLabel.app"
fi
