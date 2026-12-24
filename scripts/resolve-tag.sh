#!/usr/bin/env bash
# resolve-tag.sh <tag> — find the module a release tag belongs to and print
# step outputs: version (without tag prefix and "v"), module and module_dir.
#
# With CHAGG_GITHUB_APP=true the workflow runs for every tag that looks like a
# version, so a tag that is no <prefix>[v]X.Y.Z of a module is a notice instead
# of an error, and all outputs are empty.
set -euo pipefail
# shellcheck source=scripts/modules.sh
. "$(dirname "$0")/modules.sh"
# shellcheck source=scripts/app.sh
. "$(dirname "$0")/app.sh"

TAG="${1:?usage: resolve-tag.sh <tag>}"

# The longest tag prefix wins. A module without one (usually the root) takes
# the tags no other module claims.
VERSION_RE='^v?[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'
APP=false
[ "${CHAGG_GITHUB_APP:-}" != true ] || APP=true
NAME="" DIR="" PREFIX="" MATCHED=false PREFIXES=""
MODULES=$(list_modules)
while IFS=$'\t' read -r name dir prefix; do
  [ -n "$dir" ] || continue
  PREFIXES="$PREFIXES '$prefix'"
  case "$TAG" in "$prefix"*) ;; *) continue ;; esac
  if [ "$APP" = true ] && ! [[ "${TAG#"$prefix"}" =~ $VERSION_RE ]]; then continue; fi
  if [ "$MATCHED" = false ] || [ ${#prefix} -gt ${#PREFIX} ]; then
    NAME="$name" DIR="$dir" PREFIX="$prefix" MATCHED=true
  fi
done <<< "$MODULES"

if [ "$MATCHED" = false ] && [ "$APP" = true ]; then
  annotate notice "Nothing to send" "Tag '$TAG' is not a version of an app with notes in this repository${PREFIXES:+ (tag prefixes:$PREFIXES)}." >&2
  printf 'version=\nmodule=\nmodule_dir=\n'
  exit 0
fi
if [ "$MATCHED" = false ] && [ -n "$MODULES" ]; then
  echo "::error title=chagg release::Tag '$TAG' belongs to no chagg module of this repository (tag prefixes:$PREFIXES)." >&2
  exit 1
fi

VERSION="${TAG#"$PREFIX"}"
echo "version=${VERSION#v}"
echo "module=${NAME:-.}"
echo "module_dir=${DIR:-.}"
