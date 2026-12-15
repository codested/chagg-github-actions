# modules.sh — sourced by the other scripts: the chagg modules of the repository.
# shellcheck shell=bash

# list_modules prints one line per module: name, directory, tag prefix (tab
# separated). The root module is named "." when it has no name of its own.
list_modules() {
  chagg -q config modules --format json | jq -r '
    .modules[]
    | (.changes_dir | sub("/?\\.changes$"; "") | if . == "" then "." else . end) as $dir
    | [(if .name == "" then "." else .name end), $dir, .tag_prefix]
    | @tsv'
}

# pr_entries <base-ref> <module-dir> prints the change entries of the module the
# branch adds or changes, one path per line. Images next to them are no
# entries, and neither is an entry that only moved to another folder.
pr_entries() {
  git diff --name-only -M --diff-filter=AM "$1...HEAD" -- "$2/.changes" | grep '\.md$' || true
}

# skip_label prints the first of the pull request's labels (PR_LABELS, a JSON
# list) that is one of SKIP_LABELS, or nothing.
skip_label() {
  jq -rn --arg labels "${PR_LABELS:-null}" --arg skip "${SKIP_LABELS:-}" '
    [$skip | splits("[,\n]") | gsub("^\\s+|\\s+$"; "") | select(. != "")] as $skip
    | first(($labels | fromjson // [])[] | select(IN($skip[]))) // empty'
}
