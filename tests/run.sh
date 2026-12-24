#!/usr/bin/env bash
# run.sh — test the scripts behind the actions: a repository with two modules,
# one with a single module, and a local server in place of chagg. Installing
# chagg is tested with a fake release, for every operating system.
# Needs chagg, jq, node and python3.
set -euo pipefail

SCRIPTS="$(cd "$(dirname "$0")/../scripts" && pwd)"
WORK=$(mktemp -d)
export LOG="$WORK/requests"
touch "$LOG"

cat > "$WORK/server.py" <<'PY'
# Logs "<method> <path> <key> <releases> <commit> <files>" per request.
import http.server, json, os, re
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        groups = commit = "-"
        if self.path == "/changelogs":
            doc = json.loads(body)
            groups = ",".join(g["version"] for g in doc["groups"]) or "none"
            commit = doc.get("commit_sha", "-")
        files = ",".join(f.decode() for f in re.findall(rb'filename="([^"]+)"', body)) or "-"
        key = self.headers["Authorization"].removeprefix("Bearer ")
        with open(os.environ["LOG"], "a") as f:
            print("POST", self.path, key, groups, commit, files, file=f)
        self.send_response(204); self.end_headers()
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(os.environ["LOG"] + ".port", "w").write(str(s.server_port))
s.serve_forever()
PY
python3 "$WORK/server.py" & SERVER=$!
trap 'kill $SERVER; rm -rf "$WORK"' EXIT
until [ -s "$LOG.port" ]; do sleep 0.1; done
CHAGG_API_URL="http://127.0.0.1:$(cat "$LOG.port")"; export CHAGG_API_URL

FAILED=0
# expect <what> <wanted> <got>
expect() {
  if [ "$2" = "$3" ]; then echo "ok    $1"; else
    FAILED=1; printf 'FAIL  %s\n--- wanted\n%s\n--- got\n%s\n' "$1" "$2" "$3"
  fi
}
# requests prints what the server got since the last call.
requests() { cat "$LOG"; : > "$LOG"; }
commit() { git add -A; git commit -qm "$1"; }
new_repo() {
  mkdir "$WORK/$1"; cd "$WORK/$1"
  git init -q -b main .; git config user.email t@example.com; git config user.name t; git config commit.gpgsign false; git config tag.gpgsign false
}
entry() { mkdir -p "$(dirname "$1")"; printf '# %s\n\nMore about it.\n' "$2" > "$1"; }
PNG='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='

# ── Two modules, no root module ──────────────────────────────────────────────
new_repo several
cat > .chagg.yaml <<'YAML'
modules:
  - {name: shop, changes-dir: app/shop/.changes, tag-prefix: my_module_}
  - {name: api, changes-dir: services/api/.changes, tag-prefix: pkg/api-}
release:
  v-prefix: never
YAML
entry app/shop/.changes/fix__one.md "Shop one"
base64 -d <<< "$PNG" > services.png
entry services/api/.changes/feature__one.md "Api one"
printf '\n![A screen](shot.png)\n' >> services/api/.changes/feature__one.md
mv services.png services/api/.changes/shot.png
commit one
git tag my_module_1.0.0; git tag pkg/api-1.0.0
sleep 1
git switch -qc pr
entry app/shop/.changes/fix__two.md "Shop two"; commit two
KEYS=$'\n  shop: key-shop\n  api:key-api  \n'

expect "preview names only the modules the branch adds entries to" "## shop" "$("$SCRIPTS/preview.sh" main | grep '^## ')"
expect "preview shows the entry" 1 "$("$SCRIPTS/preview.sh" main | grep -c "Shop two")"
code=0; "$SCRIPTS/check-pr-entries.sh" main > /dev/null || code=1; expect "new entries are valid" 0 $code
git switch -q main; git switch -qc broken
printf -- '---\nbump: huge\n---\n\n# Bad\n' > app/shop/.changes/fix__bad.md; commit bad
code=0; "$SCRIPTS/check-pr-entries.sh" main > /dev/null 2>&1 || code=1; expect "a broken entry in a module fails" 1 $code
# require <labels JSON> prints whether the branch passes the entry check.
require() {
  if PR_LABELS="$1" SKIP_LABELS=$'no-changelog, my deps\n  bot' "$SCRIPTS/require-entry.sh" main > "$WORK/out"; then echo pass; else echo fail; fi
}
git switch -q main; git switch -qc changed
printf 'A correction.\n' >> services/api/.changes/feature__one.md; commit changed
expect "a changed entry counts, also a released one" "## api" "$("$SCRIPTS/preview.sh" main | grep '^## ')"
expect "a changed entry is enough" pass "$(require '[]')"
expect "nothing unreleased is said" 1 "$("$SCRIPTS/preview.sh" main | grep -c 'No unreleased changes')"
git switch -q main; git switch -qc moved
mkdir app/shop/.changes/1.0.0; git mv app/shop/.changes/fix__one.md app/shop/.changes/1.0.0/; commit moved
expect "a moved entry does not count" "> [!WARNING]" "$("$SCRIPTS/preview.sh" main | head -1)"
expect "a moved entry is not enough" fail "$(require '[]')"
git switch -q main; git switch -qc none
expect "no entries, no label: fails" fail "$(require '[]')"
expect "the error names the labels" 1 "$(grep -c 'label the pull request no-changelog or my deps or bot' "$WORK/out")"
expect "no entries, another label: fails" fail "$(require '["deps"]')"
expect "no entries, a skip label: passes" pass "$(require '["ui","my deps"]')"
# shellcheck disable=SC2016 # backticks are markdown
expect "the preview says the label excuses it" 'No change entry needed: this PR has the label `bot`.' "$(PR_LABELS='["bot"]' SKIP_LABELS=bot "$SCRIPTS/preview.sh" main)"
expect "no entries: a warning" "> [!WARNING]" "$("$SCRIPTS/preview.sh" main | head -1)"
git switch -q pr

CHAGG_API_KEYS="$KEYS" COMMIT_SHA=abc "$SCRIPTS/upload.sh" staging > "$WORK/out"
expect "staging goes to each module's project" $'POST /changelogs key-shop staging abc -\nPOST /changelogs key-api none abc -' "$(requests)"
expect "keys are not printed" "" "$(grep key- "$WORK/out" || true)"
CHAGG_API_KEYS="$KEYS" "$SCRIPTS/upload.sh" history > /dev/null
expect "history with images" $'POST /changelogs key-shop staging,my_module_1.0.0 - -\nPOST /changelogs key-api pkg/api-1.0.0 - -\nPOST /changelogs/api-1.0.0/resources key-api - - .changes/shot.png' "$(requests)"
CHAGG_API_KEYS="$KEYS" MODULE=api RELEASE_TAG=pkg/api-1.0.0 DEPLOYED_VERSION=1.0.0 "$SCRIPTS/upload.sh" release > /dev/null
expect "a release goes to its module only, and is reported" $'POST /changelogs key-api pkg/api-1.0.0 - -\nPOST /changelogs/api-1.0.0/resources key-api - - .changes/shot.png\nPOST /releases/1.0.0/deployments key-api - - -' "$(requests)"
CHAGG_API_KEYS=$'shop:\napi: key-api' "$SCRIPTS/upload.sh" staging > "$WORK/out"
expect "an empty key is skipped with a warning" "POST /changelogs key-api none - - 1" "$(requests) $(grep -c '::warning.*shop' "$WORK/out")"
CHAGG_API_KEYS="api: key-api" "$SCRIPTS/upload.sh" staging > /dev/null
expect "a module without a line is left out" "POST /changelogs key-api none - -" "$(requests)"
for bad in "KEYS=web: key-x" "KEYS=key-x" "KEY=key-x"; do
  code=0; env "CHAGG_API_$bad" "$SCRIPTS/upload.sh" staging > "$WORK/out" || code=1
  expect "refused: ${bad%%=*}" "1 " "$code $(grep -o 'key-x' "$WORK/out" || true)"
done
code=0; CHAGG_API_KEY=key-x MODULE=api RELEASE_TAG=pkg/api-1.0.0 "$SCRIPTS/upload.sh" release > /dev/null || code=1
expect "refused: one key for a release of several modules" 1 $code
expect "nothing sent when refused" "" "$(requests)"
CHAGG_API_KEYS="api: key-api" CHAGG_API_URL=http://127.0.0.1:1 "$SCRIPTS/upload.sh" staging > "$WORK/out" 2>&1
expect "chagg down is a warning" 1 "$(grep -c '::warning' "$WORK/out")"

expect "tag of a module" $'version=1.0.0\nmodule=shop\nmodule_dir=app/shop' "$("$SCRIPTS/resolve-tag.sh" my_module_1.0.0)"
expect "tag prefix with a slash" $'version=1.0.0\nmodule=api\nmodule_dir=services/api' "$("$SCRIPTS/resolve-tag.sh" pkg/api-v1.0.0)"
code=0; "$SCRIPTS/resolve-tag.sh" 1.0.0 > /dev/null 2>&1 || code=1; expect "tag of no module" 1 $code

# ── One module at the root, as before ────────────────────────────────────────
new_repo single
entry .changes/fix__one.md "One"; commit one; git tag v1.0.0
sleep 1
git switch -qc pr; entry .changes/fix__two.md "Two"; commit two
expect "single module: the preview has no module name" "## Unreleased" "$("$SCRIPTS/preview.sh" main | grep '^## ')"
CHAGG_API_KEY=key COMMIT_SHA=abc "$SCRIPTS/upload.sh" staging > /dev/null
expect "single module: one key" "POST /changelogs key staging abc -" "$(requests)"
git tag v2.0.0
expect "notes of the newest tag" $'## 2.0.0\nTwo' "$("$SCRIPTS/notes.sh" v2.0.0 | grep -oE '^## .*|Two|One')"
expect "notes of an older tag" $'## 1.0.0\nOne' "$("$SCRIPTS/notes.sh" v1.0.0 | grep -oE '^## .*|Two|One')"
expect "notes of a tag without entries" "" "$("$SCRIPTS/notes.sh" v3.0.0)"
CHAGG_API_KEY=key RELEASE_TAG=v1.0.0 "$SCRIPTS/upload.sh" release > /dev/null
expect "an older tag uploads its own release" "POST /changelogs key v1.0.0 - -" "$(requests)"
expect "single module: tag" $'version=1.0.0\nmodule=.\nmodule_dir=.' "$("$SCRIPTS/resolve-tag.sh" v1.0.0)"

# ── No changes yet, and the deploy report never fails ─────────────────────────
new_repo empty
git commit -q --allow-empty -m one
CHAGG_API_KEY=key "$SCRIPTS/upload.sh" staging > /dev/null; expect "no .changes folder: nothing sent" "" "$(requests)"
code=0; CHAGG_API_KEY="" "$SCRIPTS/report-deployment.sh" 1.0.0 fly-io "$CHAGG_API_URL" > /dev/null || code=1
expect "a deploy report without a key is a warning" 0 $code

# ── A shallow checkout, as actions/checkout makes it by default ───────────────
cd "$WORK/single"
git clone -q --depth 1 --branch v1.0.0 "file://$WORK/single" "$WORK/shallow" 2> /dev/null
cd "$WORK/shallow"
git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
"$SCRIPTS/full-history.sh" > /dev/null
expect "the full history is fetched, with all tags and branches" "false v1.0.0 v2.0.0 origin/main" \
  "$(git rev-parse --is-shallow-repository) $(git tag | xargs) $(git for-each-ref --format='%(refname:short)' refs/remotes/origin/main)"
expect "a full checkout is left alone" "" "$("$SCRIPTS/full-history.sh")"
git clone -q --depth 1 "file://$WORK/single" "$WORK/cut-off"; cd "$WORK/cut-off"
git remote set-url origin "$WORK/gone"
code=0; "$SCRIPTS/full-history.sh" > "$WORK/out" 2>&1 || code=1
expect "without access: an error that names the fix" "1 1" "$code $(grep -c "::error.*fetch-depth: 0" "$WORK/out")"

# ── The pull request comment ──────────────────────────────────────────────────
cat > "$WORK/comment.js" <<'JS'
// Runs pr-comment.js against a pull request with the comments in argv[3], and
// prints what it did. argv[4] is the status GitHub answers writes with.
const [, , script, comments, status] = process.argv;
const all = JSON.parse(comments);
const did = [];
const write = (what) => async (args) => {
  if (status) throw Object.assign(new Error('Resource not accessible by integration'), { status: Number(status) });
  did.push(`${what} ${args.comment_id ?? args.issue_number} ${args.body.split('\n').pop()}`);
};
const listComments = async ({ page = 1, per_page = 30 }) => ({ data: all.slice((page - 1) * per_page, page * per_page) });
const github = {
  rest: { issues: { listComments, updateComment: write('update'), createComment: write('create') } },
  paginate: async (method, args) => {
    const items = [];
    for (let page = 1; ; page++) {
      const { data } = await method({ ...args, page });
      items.push(...data);
      if (data.length < args.per_page) return items;
    }
  },
};
const summary = { addRaw: (text) => ({ write: async () => did.push(`summary ${text}`) }) };
const core = { notice: () => did.push('notice'), summary };
const context = { repo: { owner: 'o', repo: 'r' }, issue: { number: 7 } };
require(script)({ github, context, core, preview: 'PREVIEW' })
  .then(() => console.log(did.join(', ')), (error) => console.log(`failed ${error.status}`));
JS
comment() { node "$WORK/comment.js" "$SCRIPTS/pr-comment.js" "$@"; }
OURS='{"id": 42, "body": "<!-- chagg-pr-preview -->\nold"}'
others() { jq -nc --argjson ours "$2" "[range($1) | {id: ., body: \"hi\"}] + \$ours"; }
expect "the first comment is created" "create 7 PREVIEW" "$(comment '[]')"
expect "a later run updates it" "update 42 PREVIEW" "$(comment "[$OURS]")"
expect "it is found behind 250 other comments" "update 42 PREVIEW" "$(comment "$(others 250 "[$OURS]")")"
expect "a reply that quotes it is not taken for it" "create 7 PREVIEW" "$(comment '[{"id": 1, "body": "> <!-- chagg-pr-preview -->\n> old\n\nThanks"}]')"
expect "a token that can't write: a notice and the summary" "notice, summary PREVIEW" "$(comment '[]' 403)"
expect "a token that can't update either" "notice, summary PREVIEW" "$(comment "[$OURS]" 403)"
expect "other errors are not hidden" "failed 500" "$(comment '[]' 500)"

# ── Installing chagg ──────────────────────────────────────────────────────────
# A copy of the script, with checksums of a fake release: "gh" copies its files,
# "cygpath" stands in for the one of Git Bash.
INSTALL="$WORK/install"
mkdir -p "$INSTALL"/{scripts,release,fakes,nounzip}
cp "$SCRIPTS/install-chagg.sh" "$INSTALL/scripts/"
export RELEASE="$INSTALL/release"
for asset in linux-amd64 linux-arm64 darwin-amd64 darwin-arm64; do echo "binary $asset" > "$RELEASE/chagg-$asset"; done
python3 -I - "$RELEASE" <<'PY'
import sys, zipfile
for arch in ("amd64", "arm64"):
    with zipfile.ZipFile(f"{sys.argv[1]}/chagg-windows-{arch}.zip", "w") as z:
        z.writestr("README.md", "readme")
        z.writestr("chagg.exe", f"binary windows-{arch}\n")
PY
cat > "$INSTALL/fakes/curl" <<'SH'
#!/usr/bin/env bash
# curl <options> -o <file> <url>
while [ "$1" != -o ]; do shift; done
[[ "$3" == https://github.com/codested/chagg/releases/download/9.9.9/* ]] && cp "$RELEASE/${3##*/}" "$2"
SH
cat > "$INSTALL/fakes/gh" <<'SH'
#!/usr/bin/env bash
# gh release download <version> --repo <repo> --pattern <asset> --output <file>
[ "$3 $5" = "9.9.9 codested/chagg" ] && cp "$RELEASE/$7" "$9"
SH
cat > "$INSTALL/fakes/cygpath" <<'SH'
#!/usr/bin/env bash
if [ "$1" = -w ]; then echo "win:$2"; else echo "$2"; fi
SH
# Windows' tar.exe: -xf <zip> -C <dir> <file>
mkdir -p "$INSTALL/windows/System32"
cat > "$INSTALL/windows/System32/tar.exe" <<'SH'
#!/usr/bin/env bash
/usr/bin/env python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extract(sys.argv[3], sys.argv[2])' "${2#win:}" "${4#win:}" "$5"
SH
chmod +x "$INSTALL"/fakes/* "$INSTALL/windows/System32/tar.exe"
# A PATH without unzip.
for tool in awk bash cat chmod cp cut dirname env mkdir mktemp mv python3 rm; do ln -s "$(command -v $tool)" "$INSTALL/nounzip/$tool"; done
cp "$INSTALL"/fakes/* "$INSTALL/nounzip/"
sha() { if command -v sha256sum > /dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }
pin() { { echo "# chagg 9.9.9"; (cd "$RELEASE" && sha chagg-*); } > "$INSTALL/scripts/chagg-checksums.txt"; }
# install <RUNNER_OS> <RUNNER_ARCH> [PATH] prints the PATH entry and the binary.
install() {
  rm -rf "$INSTALL/temp" "$INSTALL/path"; mkdir "$INSTALL/temp"; : > "$INSTALL/path"
  env PATH="${3:-$INSTALL/fakes:$PATH}" RUNNER_OS="$1" RUNNER_ARCH="$2" RUNNER_TEMP="$INSTALL/temp" \
    SYSTEMROOT="$INSTALL/windows" GITHUB_PATH="$INSTALL/path" bash "$INSTALL/scripts/install-chagg.sh" > "$WORK/out" 2>&1 || echo failed
  sed "s|$INSTALL/||" "$INSTALL/path"
  (cd "$INSTALL/temp" && find . -type f -perm -u+x -exec cat {} \; -print)
}
pin
expect "install on Linux" $'temp/chagg-bin\nbinary linux-amd64\n./chagg-bin/chagg' "$(install Linux X64)"
expect "install on macOS" $'temp/chagg-bin\nbinary darwin-arm64\n./chagg-bin/chagg' "$(install macOS ARM64)"
expect "install on Windows, from the zip" $'win:temp/chagg-bin\nbinary windows-amd64\n./chagg-bin/chagg.exe' "$(install Windows X64)"
ln -s "$(command -v sha256sum || command -v shasum)" "$INSTALL/nounzip/"
expect "install on Windows without unzip" $'win:temp/chagg-bin\nbinary windows-arm64\n./chagg-bin/chagg.exe' "$(install Windows ARM64 "$INSTALL/nounzip")"
rm -f "$INSTALL"/nounzip/sha*
expect "no tool to check the hash: not installed" "failed 1" "$(install Linux X64 "$INSTALL/nounzip") $(grep -c "can't be checked" "$WORK/out")"
expect "another architecture: not installed" "failed" "$(install Linux ARM)"
echo tampered >> "$RELEASE/chagg-linux-amd64"
expect "a changed file: not installed" "failed 1" "$(install Linux X64) $(grep -c 'checksum of chagg-linux-amd64 .* is wrong' "$WORK/out")"
pin; sed -i.bak '/linux-arm64/d' "$INSTALL/scripts/chagg-checksums.txt"
expect "a file without a checksum: not installed" "failed 1" "$(install Linux ARM64) $(grep -c 'No checksum for chagg-linux-arm64' "$WORK/out")"
pin; rm "$RELEASE/chagg-darwin-arm64"
expect "a failed download: not installed" "failed" "$(install macOS ARM64)"

expect "the pinned release has a checksum per file" 6 "$(grep -cE '^[0-9a-f]{64}  chagg-(darwin|linux|windows)-(amd64|arm64)(\.zip)?$' "$SCRIPTS/chagg-checksums.txt")"
# A chagg on the runner.
pin; mkdir -p "$INSTALL/own"
own() { cp "$1" "$INSTALL/own/chagg"; chmod +x "$INSTALL/own/chagg"; }
own "$RELEASE/chagg-linux-arm64"; mv "$RELEASE/chagg-linux-arm64" "$INSTALL/away"
expect "the pinned chagg is on the runner: used, nothing downloaded" " 1" "$(install Linux ARM64 "$INSTALL/own:$INSTALL/fakes:$PATH") $(grep -c 'Using chagg 9.9.9' "$WORK/out")"
own "$RELEASE/chagg-linux-amd64"
expect "another chagg is on the runner, downloads are blocked: the error says what to do" "failed 1" "$(install Linux ARM64 "$INSTALL/own:$INSTALL/fakes:$PATH") $(grep -c '::error.*release-assets.githubusercontent.com.*installed on the runner' "$WORK/out")"
mv "$INSTALL/away" "$RELEASE/chagg-linux-arm64"
expect "another chagg is on the runner: the pinned one is installed" $'temp/chagg-bin\nbinary linux-arm64\n./chagg-bin/chagg' "$(install Linux ARM64 "$INSTALL/own:$INSTALL/fakes:$PATH")"
ln -s "$(command -v sha256sum || command -v shasum)" "$INSTALL/nounzip/"
rm "$INSTALL/nounzip/curl"
expect "without curl, gh still does" $'temp/chagg-bin\nbinary linux-arm64\n./chagg-bin/chagg' "$(install Linux ARM64 "$INSTALL/nounzip")"
rm "$INSTALL/nounzip/gh"
expect "without curl and gh: the error names curl" "failed 1" "$(install Linux X64 "$INSTALL/nounzip") $(grep -c 'This runner has no .curl.' "$WORK/out")"

expect "every action installs chagg with the script" "" "$(grep -lE 'gh release download|releases/download' "$SCRIPTS"/../*/action.yml || true)"

exit $FAILED
