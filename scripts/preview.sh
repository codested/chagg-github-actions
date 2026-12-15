#!/usr/bin/env bash
# preview.sh <base-ref> — print the pull request comment: the unreleased
# changes of every module the pull request adds entries to, or a warning when
# it adds none. With several modules each section is named after its module.
set -euo pipefail
# shellcheck source=scripts/modules.sh
. "$(dirname "$0")/modules.sh"

MODULES=$(list_modules)
COUNT=$(grep -c . <<< "$MODULES" || true)
FOUND=false
while IFS=$'\t' read -r name dir _; do
  [ -n "$dir" ] || continue
  [ -n "$(new_entries "$1" "$dir")" ] || continue
  FOUND=true
  # Without the top-level "# Changelog" heading, so the version and type
  # headings sit at a sensible level inside the comment.
  SECTION=$(cd "$dir" && chagg generate --only-staging | tail -n +3)
  if [ "$COUNT" -gt 1 ]; then
    [ "$name" = "." ] && name="Repository"
    SECTION="## ${name}"$'\n'"$(sed '1{/^## /d;}' <<< "$SECTION")"
  fi
  printf '%s\n\n' "$SECTION"
done <<< "$MODULES"

if [ "$FOUND" = false ]; then
  # shellcheck disable=SC2016 # backticks are markdown
  printf '%s\n' \
    '> [!WARNING]' \
    '> **No change entries detected.**' \
    '> This PR does not add any files to a `.changes/` directory.' \
    '> If it includes user-facing changes, please run `chagg add <name> --type <type>`.'
fi
