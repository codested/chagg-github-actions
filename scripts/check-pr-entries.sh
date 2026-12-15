#!/usr/bin/env bash
# check-pr-entries.sh <base-ref> — validate the change entries a pull request
# adds or changes, in every module. Other entries are left alone, so a problem in one of
# them doesn't block unrelated work.
set -euo pipefail
# shellcheck source=scripts/modules.sh
. "$(dirname "$0")/modules.sh"

FILES=()
MODULES=$(list_modules)
while IFS=$'\t' read -r _ dir _; do
  [ -n "$dir" ] || continue
  while IFS= read -r file; do
    [ -n "$file" ] && FILES+=("$file")
  done < <(pr_entries "$1" "$dir")
done <<< "$MODULES"

if [ ${#FILES[@]} -eq 0 ]; then
  echo "No new or changed entries in this pull request."
  exit 0
fi
chagg check "${FILES[@]}"
