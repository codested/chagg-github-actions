#!/usr/bin/env bash
# notes.sh <tag> — print the changelog section of a release tag, starting with
# its version heading. Run it in the module's directory. Prints nothing when
# the release has no entries.
set -euo pipefail

TAG="${1:?usage: notes.sh <tag>}"

JSON=$(chagg generate -n 0 --show-staging=false --format json)
TITLE=$(jq -r --arg tag "$TAG" '.groups[] | select(.version == $tag) | .title' <<< "$JSON")
[ -n "$TITLE" ] || exit 0

# A section ends at the next release's heading. The titles come first, so a
# "## " line inside an entry is not taken for one.
awk -v title="$TITLE" '
  NR == FNR { heads["## " $0] = 1; next }
  $0 in heads { on = ($0 == "## " title) }
  on { print }
' <(jq -r '.groups[].title' <<< "$JSON") <(chagg generate -n 0 --show-staging=false)
