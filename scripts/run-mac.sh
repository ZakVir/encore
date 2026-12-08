#!/usr/bin/env bash
# Launch exactly one Encore Mac app instance (never several).
# Usage: scripts/run-mac.sh [build-dir] [-- app arguments...]
# Quits every running copy first, then launches the given build and waits until it's the only one.
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD_DIR="${1:-build/dd}"
shift || true
[[ "${1:-}" == "--" ]] && shift

APP="$BUILD_DIR/Build/Products/Debug/Encore.app"
[[ -d "$APP" ]] || { echo "No build at $APP" >&2; exit 1; }

# Quit any running copies (any build folder), and wait until they're gone.
pkill -f "Encore.app/Contents/MacOS/Encore" 2>/dev/null || true
for _ in {1..50}; do
    pgrep -f "Encore.app/Contents/MacOS/Encore" >/dev/null || break
    sleep 0.1
done
pkill -9 -f "Encore.app/Contents/MacOS/Encore" 2>/dev/null || true

open -n "$APP" --args "$@"
sleep 1
COUNT=$(pgrep -f "Encore.app/Contents/MacOS/Encore" | wc -l | tr -d ' ')
echo "Encore running: $COUNT instance(s)"
[[ "$COUNT" == "1" ]] || { echo "Expected exactly one instance" >&2; exit 1; }
