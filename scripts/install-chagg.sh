#!/usr/bin/env bash
# install-chagg.sh — download the chagg CLI, check it and put it on PATH for
# later steps. Every action installs chagg with this script.
#
# The version and the SHA-256 of each file are pinned in chagg-checksums.txt
# (change it with update-chagg.sh). A file with another hash is never run.
# The binary goes to RUNNER_TEMP, so the checkout stays clean. On Linux and
# macOS, a chagg already on the runner is used when it is the pinned file, so a
# runner needs no access to GitHub's release downloads.
set -euo pipefail

PINNED="$(cd "$(dirname "$0")" && pwd)/chagg-checksums.txt"

fail() { echo "::error title=chagg install::$1"; exit 1; }

EXE=""
EXT=""
case "$RUNNER_OS" in
  Linux)   OS=linux ;;
  macOS)   OS=darwin ;;
  Windows) OS=windows EXE=".exe" EXT=".zip" ;;
  *) fail "Unsupported operating system: $RUNNER_OS" ;;
esac
case "$RUNNER_ARCH" in
  X64)   ARCH=amd64 ;;
  ARM64) ARCH=arm64 ;;
  *) fail "Unsupported architecture: $RUNNER_ARCH" ;;
esac
ASSET="chagg-${OS}-${ARCH}${EXT}"

VERSION=$(awk '$1 == "#" && $2 == "chagg" { print $3; exit }' "$PINNED")
EXPECTED=$(awk -v name="$ASSET" '$2 == name { print $1; exit }' "$PINNED")
[ -n "$VERSION" ] || fail "No chagg version in $PINNED."
[[ "$EXPECTED" =~ ^[0-9a-f]{64}$ ]] || fail "No checksum for $ASSET in $PINNED."

# Hash stdin, not a file name: sha256sum puts a backslash in front of the hash
# when the name has one, as RUNNER_TEMP does on Windows.
sha256() {
  if command -v sha256sum > /dev/null; then sha256sum
  elif command -v shasum > /dev/null; then shasum -a 256
  else fail "Neither sha256sum nor shasum found, so the chagg download can't be checked." >&2
  fi | cut -d ' ' -f 1
}

# extract_exe <zip> <dir>. Git Bash comes with unzip. Without it, Windows' own
# tar reads zip files; the tar of Git Bash does not.
extract_exe() {
  if command -v unzip > /dev/null; then
    unzip -q -o "$1" chagg.exe -d "$2"
  else
    "$(cygpath -u "${SYSTEMROOT:-C:\\Windows}")/System32/tar.exe" \
      -xf "$(cygpath -w "$1")" -C "$(cygpath -w "$2")" chagg.exe
  fi
}

FOUND=$(command -v chagg || true)
if [ "$OS" != windows ] && [ -f "$FOUND" ] && [ "$(sha256 < "$FOUND")" = "$EXPECTED" ]; then
  echo "Using chagg $VERSION at $FOUND, checksum verified."
  exit 0
fi

# download <file> gets the asset. gh, the only way until now, still does for a
# runner without curl.
download() {
  if command -v curl > /dev/null; then
    curl -fsSL --retry 3 --connect-timeout 20 --max-time 300 -o "$1" \
      "https://github.com/codested/chagg/releases/download/$VERSION/$ASSET"
  elif command -v gh > /dev/null; then
    gh release download "$VERSION" --repo codested/chagg --pattern "$ASSET" --output "$1"
  else
    fail "This runner has no \`curl\`. Install it, or choose another runner."
  fi
}

DOWNLOAD=$(mktemp -d)
trap 'rm -rf "$DOWNLOAD"' EXIT
download "$DOWNLOAD/$ASSET" \
  || fail "Could not download $ASSET of chagg $VERSION. The runner needs access to github.com and release-assets.githubusercontent.com. On Linux and macOS, chagg $VERSION installed on the runner works too."

ACTUAL=$(sha256 < "$DOWNLOAD/$ASSET")
[ "$ACTUAL" = "$EXPECTED" ] \
  || fail "The checksum of $ASSET (chagg $VERSION) is wrong, so it was not installed. Expected $EXPECTED, got $ACTUAL."

if [ "$OS" = windows ]; then
  extract_exe "$DOWNLOAD/$ASSET" "$DOWNLOAD" || fail "Could not unpack $ASSET."
  ASSET=chagg.exe
fi

BIN_DIR="$RUNNER_TEMP/chagg-bin"
mkdir -p "$BIN_DIR"
mv -f "$DOWNLOAD/$ASSET" "$BIN_DIR/chagg$EXE"
chmod +x "$BIN_DIR/chagg$EXE"
# Steps with another shell (pwsh, cmd) read PATH too: give them a Windows path.
if [ "$OS" = windows ]; then BIN_DIR=$(cygpath -w "$BIN_DIR"); fi
echo "$BIN_DIR" >> "$GITHUB_PATH"
echo "Installed chagg $VERSION, checksum verified."
