#!/usr/bin/env bash
# update-chagg.sh <version> — make the actions use another chagg release: write
# its version and checksums to chagg-checksums.txt. Run it by hand and commit
# the result. Needs gh, logged in.
set -euo pipefail

VERSION="${1:?usage: update-chagg.sh <version>}"
PINNED="$(cd "$(dirname "$0")" && pwd)/chagg-checksums.txt"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
gh release download "$VERSION" --repo codested/chagg --pattern checksums.txt --dir "$TMP"
# GitHub signs the file list of an immutable release: this is the checksums.txt
# the release was published with.
gh release verify-asset "$VERSION" "$TMP/checksums.txt" --repo codested/chagg

{
  echo "# chagg $VERSION"
  echo "# Written by scripts/update-chagg.sh. The version and the checksums belong together."
  for asset in {darwin,linux}-{amd64,arm64} windows-{amd64,arm64}.zip; do
    awk -v name="chagg-$asset" '$2 == name && length($1) == 64 { print; found = 1 } END { exit !found }' "$TMP/checksums.txt" \
      || { echo "chagg $VERSION has no checksum for chagg-$asset" >&2; exit 1; }
  done
} > "$TMP/pinned"
mv "$TMP/pinned" "$PINNED"
cat "$PINNED"
