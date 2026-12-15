#!/usr/bin/env bash
# require-entry.sh <base-ref> — fail when the pull request neither adds nor
# changes a change entry, unless it carries one of the skip labels.
#
#   PR_LABELS     the pull request's labels, as a JSON list
#   SKIP_LABELS   labels that excuse it, separated by commas or new lines
set -euo pipefail
# shellcheck source=scripts/modules.sh
. "$(dirname "$0")/modules.sh"

LABEL=$(skip_label)
if [ -n "$LABEL" ]; then
  echo "No change entry needed: the pull request has the label '$LABEL'."
  exit 0
fi

MODULES=$(list_modules)
while IFS=$'\t' read -r _ dir _; do
  [ -n "$dir" ] || continue
  [ -z "$(pr_entries "$1" "$dir")" ] || exit 0
done <<< "$MODULES"

HINT=$(jq -rn --arg s "${SKIP_LABELS:-}" '[$s | splits("[,\n]") | gsub("^\\s+|\\s+$"; "") | select(. != "")] | join(" or ")')
echo "::error title=No change entry::This pull request adds or changes no change entry. Add one with 'chagg add'${HINT:+, or label the pull request $HINT if nobody needs to know about it}."
exit 1
