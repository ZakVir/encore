#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

swift build -c release --package-path EncoreKit --product encore

BIN_PATH="$(swift build --show-bin-path -c release --package-path EncoreKit)"
SRC_BIN="$BIN_PATH/encore"
DEST_DIR="$HOME/.local/bin"
DEST_BIN="$DEST_DIR/encore"

mkdir -p "$DEST_DIR"
cp "$SRC_BIN" "$DEST_BIN"
chmod +x "$DEST_BIN"

echo "Installed encore to $DEST_BIN"

case ":${PATH:-}:" in
  *":$DEST_DIR:"*) ;;
  *)
    echo "Warning: $DEST_DIR is not on your PATH." >&2
    echo "Add it to your shell profile, e.g.: export PATH=\"\$HOME/.local/bin:\$PATH\"" >&2
    ;;
esac
