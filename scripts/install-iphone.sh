#!/usr/bin/env bash
# Build Encore for a real iPhone (team 373GNFYF7D, automatic signing) and install it on every paired iPhone
# that has Developer Mode on. Usage: scripts/install-iphone.sh [device-udid]
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project Encore.xcodeproj -scheme EncoreiOS -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath build/device -allowProvisioningUpdates build -quiet
APP=build/device/Build/Products/Debug-iphoneos/Encore.app
if [[ $# -gt 0 ]]; then DEVICES=("$1"); else
  DEVICES=($(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /paired/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) print $i}'))
fi
for D in "${DEVICES[@]}"; do
  echo "Installing on $D…"
  xcrun devicectl device install app --device "$D" "$APP" || echo "  Failed on $D (is Developer Mode on? Settings > Privacy & Security > Developer Mode)"
done
