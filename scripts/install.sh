#!/bin/bash
# Builds AutoKeySwitch (Release) and installs it in Applications.
# Requires Xcode (free, from the Mac App Store). No Apple developer account needed.
#
#   ./scripts/install.sh               build, install and launch
#   ./scripts/install.sh --build-only  build only (into build/)
set -euo pipefail
cd "$(dirname "$0")/.."

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "✗ Xcode not found or not selected."
    echo "  1. Install Xcode from the Mac App Store and open it once."
    echo "  2. Then run: sudo xcode-select -s /Applications/Xcode.app"
    exit 1
fi

echo "→ Building AutoKeySwitch…"
xcodebuild -project AutoKeySwitch.xcodeproj -scheme AutoKeySwitch -configuration Release -destination "generic/platform=macOS" \
    -derivedDataPath build/DerivedData -quiet build
APP="build/DerivedData/Build/Products/Release/AutoKeySwitch.app"
echo "✓ Built: $APP"
[[ "${1:-}" == "--build-only" ]] && exit 0

DEST="/Applications"
[[ -w "$DEST" ]] || DEST="$HOME/Applications"
mkdir -p "$DEST"

if pgrep -x AutoKeySwitch >/dev/null; then
    echo "→ Quitting the running copy…"
    pkill -x AutoKeySwitch || true
    sleep 1
fi
rm -rf "$DEST/AutoKeySwitch.app"
ditto "$APP" "$DEST/AutoKeySwitch.app"
open "$DEST/AutoKeySwitch.app"
echo "✓ Installed in $DEST/AutoKeySwitch.app and launched"
