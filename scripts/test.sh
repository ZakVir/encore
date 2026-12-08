#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

swift test --package-path EncoreKit

if [[ -d "Encore.xcodeproj" ]]; then
  xcodebuild test -project Encore.xcodeproj -scheme EncoreMac -destination 'platform=macOS' -quiet
  xcodebuild build -project Encore.xcodeproj -scheme EncoreiOS -destination 'generic/platform=iOS Simulator' -quiet
fi

swift build --package-path EncoreKit --product encore
BIN_PATH="$(swift build --show-bin-path --package-path EncoreKit)"
ENCORE_BIN="$BIN_PATH/encore"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

DEMO_PKG="$TMP_DIR/demo.encore"
"$ENCORE_BIN" demo "$DEMO_PKG"
"$ENCORE_BIN" validate "$DEMO_PKG"
"$ENCORE_BIN" skiptest "$DEMO_PKG" --count 200
