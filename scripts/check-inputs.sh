#!/usr/bin/env bash
# check-inputs.sh [tool...] — first step of the actions: refuse inputs that
# contradict each other, and name the tools this runner lacks, before anything
# else runs.
#
#   CHAGG_GITHUB_APP  the github_app input
#   CHAGG_API_KEY, CHAGG_API_KEYS  the inputs of these names
set -euo pipefail

fail() { echo "::error title=chagg::$1"; exit 1; }

for tool in "$@"; do
  command -v "$tool" > /dev/null || fail "This runner has no \`$tool\`. Install it, or choose another runner."
done

case "${CHAGG_GITHUB_APP:-false}" in
  false) exit 0 ;;
  true) ;;
  *) fail "github_app must be true or false." ;;
esac

# A key that is empty, because its secret was deleted, counts as none. So does
# the "module:" that is left of a line of api_keys.
KEYS=$(sed -E 's/^[^:]*:[[:space:]]*$//' <<< "${CHAGG_API_KEYS:-}" | tr -d '[:space:]')
[ -z "${CHAGG_API_KEY:-}$KEYS" ] \
  || fail "Pass either github_app: true or an API key, not both. With the GitHub App you can remove api_key and api_keys."
