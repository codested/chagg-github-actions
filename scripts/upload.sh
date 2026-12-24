#!/usr/bin/env bash
# upload.sh staging|release|history — upload changelogs, with their images, to
# chagg: each module of the repository to its own chagg project.
#
# Environment:
#   CHAGG_API_KEYS  one "module: key" per line, for several modules
#   CHAGG_API_KEY   one key, for a repository with one module
#   CHAGG_GITHUB_APP  "true": no keys, a token for each module (ci-token.sh)
#   CHAGG_API_URL   chagg service base URL
#   MODULE          upload this module only (optional)
#   RELEASE_TAG     release: the tag whose release is uploaded
#   COMMIT_SHA      staging, history: the commit a release made in chagg tags
#                   (optional)
#   DEPLOYED_VERSION  report this version as deployed after the upload (optional)
#
# A wrong configuration fails. chagg being unreachable, or a key that is
# empty (a secret that isn't set), is only a warning. With the GitHub App, a
# module without a project in chagg is a notice.
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/modules.sh
. "$SCRIPTS/modules.sh"
# shellcheck source=scripts/app.sh
. "$SCRIPTS/app.sh"

WHAT="${1:?usage: upload.sh staging|release|history}"
case "$WHAT" in
  staging) ARGS=(--only-staging) ;;
  release) ARGS=(-n 0 --show-staging=false); : "${RELEASE_TAG:?RELEASE_TAG must be set}" ;;
  history) ARGS=(-n 0) ;;
  *) echo "Unknown upload '$WHAT'" >&2; exit 2 ;;
esac
CHAGG_API_KEYS="${CHAGG_API_KEYS:-}"
CHAGG_API_KEY="${CHAGG_API_KEY:-}"
MODULE="${MODULE:-}"
APP=false
[ "${CHAGG_GITHUB_APP:-}" != true ] || APP=true
: "${CHAGG_API_URL:?CHAGG_API_URL must be set}"

fail() { echo "::error title=chagg upload::$1"; exit 1; }
trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }

JSON=$(mktemp)
TOKEN_FILE=$(mktemp)
trap 'rm -f "$JSON" "$JSON.new" "$TOKEN_FILE"' EXIT

# app_token <module> sets key, or returns 3 or 4 as ci-token.sh does.
app_token() {
  local code=0
  : > "$TOKEN_FILE"
  "$SCRIPTS/ci-token.sh" "$1" "$TOKEN_FILE" || code=$?
  [ "$code" -ne 1 ] || exit 1
  key=$(< "$TOKEN_FILE")
  : > "$TOKEN_FILE"
  return "$code"
}

MODULES=$(list_modules)
if [ -z "$MODULES" ] && [ "$APP" = true ]; then
  # chagg sees that the workflow works, and can tell the user that only the
  # notes are missing.
  ASKED=0 UNCONNECTED=0
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    ASKED=$((ASKED + 1))
    code=0; app_token "$name" || code=$?
    [ "$code" -ne 4 ] || UNCONNECTED=$((UNCONNECTED + 1))
  done <<< "$(configured_modules)"
  if [ "$ASKED" -gt 0 ] && [ "$ASKED" -eq "$UNCONNECTED" ]; then
    annotate notice "Not connected to chagg" "This repository is not connected to a project in chagg, and has no notes yet. Connect it in chagg under New project."
  else
    annotate notice "No notes yet" "The workflow works. The repository has no notes yet: add the first one with 'chagg add'."
  fi
  exit 0
fi
if [ -z "$MODULES" ]; then
  echo "No .changes directory in this repository yet, nothing to upload."
  exit 0
fi
NAMES=$(cut -f1 <<< "$MODULES")
has_module() { grep -qxF -- "$1" <<< "$NAMES"; }
NAME_LIST=$(paste -sd ',' - <<< "$NAMES" | sed 's/,/, /g')

[ -z "$MODULE" ] || has_module "$MODULE" || fail "There is no chagg module '$MODULE'. Modules: $NAME_LIST."

# KEYS: one "module<TAB>key" per line.
KEYS=""
if [ "$APP" = true ]; then
  : # asked for below, module by module
elif [ -n "$(trim "$CHAGG_API_KEYS")" ]; then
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
  # One key can't tell the projects of several modules apart, also not with
  # MODULE: it may be another module's.
  [ "$(grep -c . <<< "$NAMES")" -eq 1 ] || fail "This repository has several chagg modules ($NAME_LIST), each with its own chagg project. Pass api_keys with one 'module: key' line per module."
  KEYS="${NAMES}"$'\t'"${CHAGG_API_KEY}"$'\n'
fi

CONNECTED=0 UNCONNECTED=""
while IFS=$'\t' read -r name dir _; do
  [ -z "$MODULE" ] || [ "$name" = "$MODULE" ] || continue
  key=""
  if [ "$APP" = true ]; then
    code=0; app_token "$name" || code=$?
    if [ "$code" -eq 4 ]; then
      UNCONNECTED="${UNCONNECTED:+$UNCONNECTED, }$name"
      continue
    fi
    CONNECTED=$((CONNECTED + 1))
    [ "$code" -eq 0 ] || continue
  elif ! grep -qF -- "${name}"$'\t' <<< "$(awk -F '\t' -v n="$name" '$1 == n' <<< "$KEYS")"; then
    echo "Module $name: no API key given, not uploaded."
    continue
  else
    key=$(awk -F '\t' -v n="$name" '$1 == n { print $2; exit }' <<< "$KEYS")
  fi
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
    if [ "$WHAT" != release ] && [ -n "${COMMIT_SHA:-}" ]; then
      jq --arg sha "$COMMIT_SHA" '. + {commit_sha: $sha}' "$JSON" > "$JSON.new"
      mv "$JSON.new" "$JSON"
    fi
    if [ "$WHAT" = release ]; then
      # This release only, whatever newer tags the repository has.
      jq --arg tag "$RELEASE_TAG" '
        .groups |= map(select(.version == $tag))
        | [.groups[].types[].entries[].id] as $ids
        | .resources = [(.resources // [])[] | select(.entry_id | IN($ids[]))]
      ' "$JSON" > "$JSON.new"
      mv "$JSON.new" "$JSON"
    fi
    CHAGG_API_KEY="$key" "$SCRIPTS/upload-changelog.sh" "$JSON" "$CHAGG_API_URL" || exit 0
    "$SCRIPTS/upload-resources.sh" "$JSON" "$key" "$CHAGG_API_URL"
    if [ -n "${DEPLOYED_VERSION:-}" ]; then
      CHAGG_API_KEY="$key" "$SCRIPTS/report-deployment.sh" "$DEPLOYED_VERSION" github-action "$CHAGG_API_URL"
    fi
  ) < /dev/null
done <<< "$MODULES"

if [ -n "$UNCONNECTED" ]; then
  TEXT="Not connected to a project in chagg, so not uploaded: $UNCONNECTED. Connect this repository in chagg under New project."
  # Normal in a fork or a copy of the repository, so no warning.
  annotate notice "Not connected to chagg" "$TEXT"
  [ "$CONNECTED" -gt 0 ] || [ -n "$MODULE" ] || summarize "**Not connected to chagg:** $TEXT"
fi
