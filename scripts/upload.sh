#!/usr/bin/env bash
# upload.sh staging|release|history — upload changelogs, with their images, to
# chagg: each module of the repository to its own chagg project.
#
# Environment:
#   CHAGG_API_KEYS  one "module: key" per line, for several modules
#   CHAGG_API_KEY   one key, for a repository with one module (or MODULE)
#   CHAGG_API_URL   chagg service base URL
#   MODULE          upload this module only (optional)
#   COMMIT_SHA      staging: the commit a release made in chagg tags (optional)
#   DEPLOYED_VERSION  report this version as deployed after the upload (optional)
#
# A wrong configuration fails. chagg being unreachable, or a key that is
# empty (a secret that isn't set), is only a warning.
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/modules.sh
. "$SCRIPTS/modules.sh"

WHAT="${1:?usage: upload.sh staging|release|history}"
case "$WHAT" in
  staging) ARGS=(--only-staging) ;;
  release) ARGS=(-n 1) ;;
  history) ARGS=(-n 0) ;;
  *) echo "Unknown upload '$WHAT'" >&2; exit 2 ;;
esac
CHAGG_API_KEYS="${CHAGG_API_KEYS:-}"
CHAGG_API_KEY="${CHAGG_API_KEY:-}"
MODULE="${MODULE:-}"
: "${CHAGG_API_URL:?CHAGG_API_URL must be set}"

fail() { echo "::error title=chagg upload::$1"; exit 1; }
trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }

MODULES=$(list_modules)
[ -n "$MODULES" ] || fail "No .changes directory in this repository."
NAMES=$(cut -f1 <<< "$MODULES")
has_module() { grep -qxF -- "$1" <<< "$NAMES"; }
NAME_LIST=$(paste -sd ',' - <<< "$NAMES" | sed 's/,/, /g')

[ -z "$MODULE" ] || has_module "$MODULE" || fail "There is no chagg module '$MODULE'. Modules: $NAME_LIST."

# KEYS: one "module<TAB>key" per line.
KEYS=""
if [ -n "$(trim "$CHAGG_API_KEYS")" ]; then
  [ -z "$CHAGG_API_KEY" ] || fail "Pass either api_key or api_keys, not both."
  while IFS= read -r line; do
    line=$(trim "$line")
    [ -n "$line" ] || continue
    # Never print the line: without a module name it may be a bare key.
    case "$line" in *:*) ;; *) fail "Every line of api_keys must read 'module: key'. Modules: $NAME_LIST." ;; esac
    name=$(trim "${line%%:*}")
    has_module "$name" || fail "api_keys names a module this repository doesn't have. Modules: $NAME_LIST."
    KEYS="${KEYS}${name}"$'\t'"$(trim "${line#*:}")"$'\n'
  done <<< "$CHAGG_API_KEYS"
else
  target="$MODULE"
  if [ -z "$target" ]; then
    [ "$(grep -c . <<< "$NAMES")" -eq 1 ] || fail "This repository has several chagg modules ($NAME_LIST), each with its own chagg project. Pass api_keys with one 'module: key' line per module."
    target="$NAMES"
  fi
  KEYS="${target}"$'\t'"${CHAGG_API_KEY}"$'\n'
fi

JSON=$(mktemp)
trap 'rm -f "$JSON" "$JSON.sha"' EXIT

while IFS=$'\t' read -r name dir _; do
  [ -z "$MODULE" ] || [ "$name" = "$MODULE" ] || continue
  if ! grep -qF -- "${name}"$'\t' <<< "$(awk -F '\t' -v n="$name" '$1 == n' <<< "$KEYS")"; then
    echo "Module $name: no API key given, not uploaded."
    continue
  fi
  key=$(awk -F '\t' -v n="$name" '$1 == n { print $2; exit }' <<< "$KEYS")
  if [ -z "$key" ]; then
    echo "::warning title=chagg upload skipped::The API key of module '$name' is empty. Is its secret set?"
    continue
  fi

  echo "Module $name:"
  # chagg reads the module of the directory it runs in, and image paths are
  # relative to that directory.
  (
    cd "$dir"
    chagg generate "${ARGS[@]}" --format json > "$JSON"
    if [ "$WHAT" = staging ] && [ -n "${COMMIT_SHA:-}" ]; then
      jq --arg sha "$COMMIT_SHA" '. + {commit_sha: $sha}' "$JSON" > "$JSON.sha"
      mv "$JSON.sha" "$JSON"
    fi
    CHAGG_API_KEY="$key" "$SCRIPTS/upload-changelog.sh" "$JSON" "$CHAGG_API_URL"
    "$SCRIPTS/upload-resources.sh" "$JSON" "$key" "$CHAGG_API_URL"
    if [ -n "${DEPLOYED_VERSION:-}" ]; then
      CHAGG_API_KEY="$key" "$SCRIPTS/report-deployment.sh" "$DEPLOYED_VERSION" github-action "$CHAGG_API_URL"
    fi
  ) < /dev/null
done <<< "$MODULES"
