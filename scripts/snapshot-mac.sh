#!/usr/bin/env bash
# Capture one Mac screen with the in-app snapshot harness, with exactly one app instance.
# Usage: scripts/snapshot-mac.sh <Screen> <out.png> [build-dir]
# Optional: SIZE=1280x800 PARTY=file.encore SET=set-id VOLUME=0.6
set -euo pipefail
cd "$(dirname "$0")/.."
SCREEN="$1"; OUT="$2"; BUILD_DIR="${3:-build/dd}"
BIN="$BUILD_DIR/Build/Products/Debug/Encore.app/Contents/MacOS/Encore"
[[ -x "$BIN" ]] || { echo "No build at $BIN" >&2; exit 1; }

pkill -f "Encore.app/Contents/MacOS/Encore" 2>/dev/null || true
sleep 0.5
pkill -9 -f "Encore.app/Contents/MacOS/Encore" 2>/dev/null || true
rm -f "$OUT"

"$BIN" -ApplePersistenceIgnoreState YES -snapshot "$SCREEN" -out "$OUT" ${SIZE:+-size "$SIZE"} ${PARTY:+-party "$PARTY"} ${SET:+-set "$SET"} ${VOLUME:+-volume "$VOLUME"} >/dev/null 2>&1 &
PID=$!
for _ in {1..250}; do            # up to 25 s
    [[ -s "$OUT" ]] && break
    kill -0 "$PID" 2>/dev/null || break
    sleep 0.1
done
sleep 0.3
kill "$PID" 2>/dev/null || true
pkill -f "Encore.app/Contents/MacOS/Encore" 2>/dev/null || true
[[ -s "$OUT" ]] && echo "Captured $OUT" || { echo "Capture failed for $SCREEN" >&2; exit 1; }
