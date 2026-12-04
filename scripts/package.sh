#!/bin/bash
# Builds a release and assembles "build/YT Client.app" with its icon and Info.plist.
# Usage: scripts/package.sh [--zip]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/YT Client.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/YTClient" "$APP/Contents/MacOS/YTClient"
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "Packaging/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature: enough to run on this Mac without a developer account.
codesign --force --deep --sign - "$APP"

echo "Built $APP"

if [[ "${1:-}" == "--zip" ]]; then
    ditto -c -k --keepParent "$APP" "build/YT-Client.zip"
    echo "Zipped build/YT-Client.zip"
fi
