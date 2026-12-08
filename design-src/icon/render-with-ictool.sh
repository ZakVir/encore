#!/bin/bash
# Renders Apple's exact Liquid Glass look for AppIcon.icon on a Mac.
# Needs Icon Composer installed (Xcode 26+, or: brew install --cask icon-composer).
set -euo pipefail
cd "$(dirname "$0")"
ICTOOL="${ICTOOL_PATH:-}"
for p in "/Applications/Icon Composer.app/Contents/Executables/ictool" \
         "/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"; do
  [ -z "$ICTOOL" ] && [ -x "$p" ] && ICTOOL="$p"
done
[ -z "$ICTOOL" ] && { echo "ictool not found. Install Icon Composer (Xcode › Open Developer Tool › Icon Composer, or brew install --cask icon-composer)."; exit 1; }
mkdir -p renders
for platform in iOS macOS; do
  for r in Default Dark ClearLight ClearDark TintedLight TintedDark; do
    "$ICTOOL" AppIcon.icon --export-image --output-file "renders/$platform-$r.png" \
      --platform "$platform" --rendition "$r" --width 1024 --height 1024 --scale 1
    echo "renders/$platform-$r.png"
  done
done
echo "Done. Open the renders folder to see Apple's real Liquid Glass versions."
