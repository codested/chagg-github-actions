#!/usr/bin/env bash
# resolve-tag.sh <tag> — find the module a release tag belongs to and print
# step outputs: version (without tag prefix and "v"), module and module_dir.
set -euo pipefail
# shellcheck source=scripts/modules.sh
. "$(dirname "$0")/modules.sh"

TAG="${1:?usage: resolve-tag.sh <tag>}"

# The longest tag prefix wins. A module without one (usually the root) takes
# the tags no other module claims.
NAME="" DIR="" PREFIX="" MATCHED=false PREFIXES=""
MODULES=$(list_modules)
while IFS=$'\t' read -r name dir prefix; do
  [ -n "$dir" ] || continue
  PREFIXES="$PREFIXES '$prefix'"
  case "$TAG" in "$prefix"*) ;; *) continue ;; esac
  if [ "$MATCHED" = false ] || [ ${#prefix} -gt ${#PREFIX} ]; then
    NAME="$name" DIR="$dir" PREFIX="$prefix" MATCHED=true
  fi
done <<< "$MODULES"

if [ "$MATCHED" = false ] && [ -n "$MODULES" ]; then
  echo "::error title=chagg release::Tag '$TAG' belongs to no chagg module of this repository (tag prefixes:$PREFIXES)." >&2
  exit 1
fi

VERSION="${TAG#"$PREFIX"}"
echo "version=${VERSION#v}"
echo "module=${NAME:-.}"
echo "module_dir=${DIR:-.}"
