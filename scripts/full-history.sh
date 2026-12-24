#!/usr/bin/env bash
# full-history.sh — fetch the rest of the history when the checkout is shallow.
# chagg needs all commits and tags to know which release a change belongs to,
# and refuses to guess without them.
set -euo pipefail

[ "$(git rev-parse --is-shallow-repository)" = true ] || exit 0

echo "The checkout has only part of the history; fetching the rest. With 'fetch-depth: 0' for actions/checkout this step is not needed."
# --force: actions/checkout stores an annotated tag it was started for as a
# plain one, which git would not replace otherwise.
git fetch --quiet --unshallow --tags --force origin || {
  echo "::error title=chagg::chagg needs the full history, and fetching it failed. Check out the repository with 'fetch-depth: 0' (actions/checkout)."
  exit 1
}
