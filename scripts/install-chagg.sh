#!/usr/bin/env bash
# install-chagg.sh — download the chagg CLI and put it on PATH for later steps.
# Needs GH_TOKEN. The binary goes to RUNNER_TEMP, so the checkout stays clean.
set -euo pipefail

VERSION="0.15.0"

OS=$(echo "$RUNNER_OS" | tr '[:upper:]' '[:lower:]')
case "$RUNNER_ARCH" in
  X64)   ARCH=amd64 ;;
  ARM64) ARCH=arm64 ;;
  *) echo "::error::Unsupported architecture: $RUNNER_ARCH"; exit 1 ;;
esac
EXT=""
[ "$OS" = "windows" ] && EXT=".exe"

BIN_DIR="$RUNNER_TEMP/chagg-bin"
mkdir -p "$BIN_DIR"
gh release download "$VERSION" --repo codested/chagg --clobber \
  --pattern "chagg-${OS}-${ARCH}${EXT}" --output "$BIN_DIR/chagg${EXT}"
chmod +x "$BIN_DIR/chagg${EXT}"
echo "$BIN_DIR" >> "$GITHUB_PATH"
