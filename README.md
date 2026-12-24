# chagg-github-actions

GitHub Actions for [chagg](https://github.com/codested/chagg) — the release-note workflow tool: you write a note with each change (a change entry, a small file in `.changes/`), and chagg makes changelogs from them.

| Action | Path | Purpose |
|--------|------|---------|
| CI     | `codested/chagg-github-actions/ci` | Validate entries, preview on PRs, upload staging changes to chagg |
| Release | `codested/chagg-github-actions/release` | Generate changelog output for a release tag |
| Deploy | `codested/chagg-github-actions/deploy` | Report a finished deploy to chagg |
| Sync | `codested/chagg-github-actions/sync` | Upload the full changelog history to chagg |
| Tag | `codested/chagg-github-actions/tag` | Tag the commit an admin released from chagg and push the tag |

## Without an API key

Connect the repository to your project in chagg with the chagg GitHub App, and set `github_app: true` in place of `api_key` or `api_keys`. The job then needs the permission `id-token: write`:

```yaml
jobs:
  changes:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      id-token: write # lets chagg see which repository the job belongs to
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: codested/chagg-github-actions/ci@0
        with:
          github_app: true
```

For each app of the repository, the action asks GitHub for an ID token and chagg for a token that is valid for 15 minutes and for that app's project only. There is no secret to store or to rename.

- Unreleased notes are sent from the default branch only, on a push, a schedule or a run you start by hand. Pull requests, also those from forks, send nothing.
- An app that isn't connected in chagg is a notice, and so is a tag that is no version of an app. When chagg can't be reached, you get a warning. The job stays green in each case.
- Without `id-token: write`, or with an API key next to `github_app: true`, the step fails and says what to change. An empty key, because its secret was deleted, counts as none.
- Everyone who can push a workflow to the repository can send notes to its projects, as with a repository secret.
- You can move one workflow at a time. API keys keep working.
- With the App, chagg can create release tags itself, so you don't need the [`tag` action](#tag-action).

This is the workflow chagg offers in its setup pull request. It is the same for one app and for several:

<details>
<summary><code>.github/workflows/chagg-sync.yml</code></summary>

```yaml
name: chagg

on:
  push:
    branches: ['main']
    # Version tags of every app in this repository; chagg finds out which.
    tags: ['**[0-9]+.[0-9]+.[0-9]+', '**[0-9]+.[0-9]+.[0-9]+-**']
  pull_request:
  workflow_dispatch:
    inputs:
      tag:
        description: Send this version tag
        type: string
        required: false
      history:
        description: Send all earlier versions too
        type: boolean
        default: false

permissions: {}

jobs:
  # Checks the notes, and sends the unreleased ones from the default branch.
  changes:
    if: github.event_name == 'pull_request' || (github.ref_type == 'branch' && inputs.tag == '' && !inputs.history)
    concurrency:
      group: chagg-${{ github.ref }} # the newest push is sent last
    runs-on: 'ubuntu-latest'
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: codested/chagg-github-actions/ci@0
        with:
          github_app: true
          pr_comment: false

  # Sends the notes of a new version.
  release:
    if: inputs.tag != '' || (github.event_name == 'push' && github.ref_type == 'tag')
    runs-on: 'ubuntu-latest'
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/checkout@v7
        with:
          ref: refs/tags/${{ inputs.tag || github.ref_name }}
          fetch-depth: 0
      - uses: codested/chagg-github-actions/release@0
        with:
          github_app: true
          tag: ${{ inputs.tag || github.ref_name }}

  # Sends all versions, once, when earlier ones are brought in.
  history:
    if: inputs.history && inputs.tag == ''
    runs-on: 'ubuntu-latest'
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: codested/chagg-github-actions/sync@0
        with:
          github_app: true
```

</details>

## The chagg CLI

`ci`, `release`, `sync` and `tag` download the chagg CLI on their own, on Linux, macOS and Windows runners (x64 and ARM64), and put it on `PATH` for later steps of the job. It is stored outside your checkout.

Each version of the actions uses one chagg release, with the SHA-256 checksum of every file recorded in [`scripts/chagg-checksums.txt`](scripts/chagg-checksums.txt). The step fails, and nothing from the download runs, when a file has another checksum.

### Your own runners

A self-hosted runner needs `bash`, `git`, `curl` and `jq`; the GitHub CLI is not needed. On Windows, `bash` is the one of Git for Windows. A step that lacks one of them says which.

In a job with `container:`, git also refuses a checkout that belongs to another user. Run `git config --global --add safe.directory "$GITHUB_WORKSPACE"` after `actions/checkout`.

The runner needs access to `github.com`, `api.github.com`, `codeload.github.com`, `*.actions.githubusercontent.com`, `release-assets.githubusercontent.com` for the chagg CLI, and `api.chagg.dev`. If release downloads are blocked, install the chagg version named in `scripts/chagg-checksums.txt` on the runner (Linux and macOS): the actions use a `chagg` on `PATH` when its checksum is the recorded one.

## How the actions fit the release flow

In chagg, three steps take a change to readers, and each project decides in **Settings → Publishing** whether a step happens on its own or waits for a person ([chagg.dev/docs/release-requests](https://chagg.dev/docs/release-requests)):

| Step | Happens on its own | Waits for a person in chagg | Actions |
|------|--------------------|-----------------------------|---------|
| 1. A new version is created | A developer pushes a tag | An owner or admin clicks **Release**: chagg sends `release.requested`, a GitHub webhook dispatches `release-requested`, a workflow tags the commit | `ci` uploads the unreleased changes, the next version and the commit; `tag` tags the commit; `release` uploads the version from the tag workflow |
| 2. The version goes live | The tag workflow deploys it | An owner or admin clicks **Approve release**: chagg sends `deployment.approved`, a GitHub webhook dispatches `deployment-approved`, your deploy workflow runs | `deploy` reports the finished deploy, when the project expects deploy reports |
| 3. The notes become public | When the version is live, or a set time later | An owner or admin clicks **Publish notes** | none |

| chagg webhook event | GitHub `repository_dispatch` type | Workflow |
|---------------------|-----------------------------------|----------|
| `release.requested` | `release-requested` | Runs the `tag` action |
| `deployment.approved` | `deployment-approved` | Deploys the version and runs the `deploy` action |

The other events (`release.uploaded`, `staging.updated`, `deployment.deployed`, `notes.published`) go to Slack or your own endpoints, not to GitHub.

Without approval, deploy in the tag workflow and end it with the `deploy` action. With approval, the tag workflow only uploads the release; the deploy runs in a workflow on `deployment-approved`, because a deploy report makes a release live whether or not it was approved.

---

## `ci` action

Runs on every push / pull request to keep change entries tidy and visible.

**What it does**

- **On pull requests** — validates only the change entries the PR adds or changes (so pre-existing issues don't block unrelated work), then posts (or updates) a sticky PR comment showing the unreleased changes of the modules it adds or changes entries of. If it adds and changes none, a warning comment is posted instead.
- **On default-branch pushes** — validates all change entries.
- **With `api_key`, on pushes, or with `github_app`, on the default branch** — uploads the staging changes to chagg. The upload carries the next version chagg computes (`next_version`, chagg CLI 0.15.0 and later) and, on the default branch only, the commit it ran on (`commit_sha`). An admin can release exactly that commit from chagg; see the [`tag` action](#tag-action).

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `github_token` | no | `github.token` | Token used to post / update PR comments |
| `pr_comment` | no | `true` | Set to `false` to disable the PR comment |
| `require_entry` | no | `false` | Set to `true` to fail pull requests without a change entry; see [Require a change entry](#require-a-change-entry) |
| `skip_labels` | no | `no-changelog` | Labels that mark a pull request as needing no entry, separated by commas or new lines |
| `github_app` | no | `false` | Set to `true` to send with the [chagg GitHub App](#without-an-api-key) instead of an API key |
| `api_key` | no | | chagg project API key; when set, staging changes are uploaded on pushes |
| `api_keys` | no | | One `module: key` line per module, for [several modules](#several-modules-in-one-repository) |
| `api_url` | no | `https://api.chagg.dev` | chagg service base URL |

### Permissions

The workflow needs `pull-requests: write` to post PR comments.

On pull requests from forks, and those of Dependabot, GitHub gives the workflow a token that can only read. The entries are checked all the same; the comment is skipped with a notice, and the preview is in the summary of the run. Keep the `pull_request` trigger: `pull_request_target` would run code of strangers with a token that can write.

### Require a change entry

With `require_entry: true`, a pull request that neither adds nor changes a change entry fails. Changing an existing entry is enough; only moving one to another folder is not. A pull request with one of the `skip_labels` passes without an entry.

Let the workflow also run when a label changes, so that adding the label clears the failure:

```yaml
on:
  pull_request:
    types: [opened, synchronize, reopened, labeled, unlabeled]

# …
      - uses: codested/chagg-github-actions/ci@0
        with:
          require_entry: true
          skip_labels: no-changelog, dependencies
```

### Usage

```yaml
# .github/workflows/ci.yml
name: CI

on:
  push:
    branches: ['**']
  pull_request:
    branches: [main]

permissions:
  contents: read
  pull-requests: write

jobs:
  changes:
    name: Verify change entries
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0   # chagg needs the full history

      - uses: codested/chagg-github-actions/ci@0
```

---

## `release` action

Runs when a semver tag is pushed. Generates release notes and exposes them (and the clean version number) as outputs.

**What it does**

1. Downloads chagg.
2. Finds the module the tag belongs to and produces the changelog of exactly that version there.
3. Exposes the markdown, the clean version string, and the module directory as outputs.
4. With `github_app` or `api_key`, uploads the release to chagg. What happens next (approval, deploy, notes) follows the project's settings in chagg.

chagg needs the full Git history to assign change entries to their release. Check out the repository with `fetch-depth: 0`; otherwise the action fetches the rest of the history itself, which needs the credentials `actions/checkout` keeps by default.

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `github_token` | no | `github.token` | Token used to download chagg on a runner without `curl` |
| `tag` | no | the tag that started the workflow | The release tag. Pass it when the workflow makes the tag itself, e.g. with `gh release create`; the action fetches it |
| `github_app` | no | `false` | Set to `true` to send with the [chagg GitHub App](#without-an-api-key) instead of an API key |
| `api_keys` | no | | One `module: key` line per module, for [several modules](#several-modules-in-one-repository) |
| `api_key` | no | | chagg project API key; when set, the release and its images are uploaded to chagg (`release.uploaded`) |
| `api_url` | no | `https://api.chagg.dev` | chagg service base URL |
| `auto_deploy` | no | `false` | With `github_app` or `api_key`: report the release as deployed right after the upload, for workflows that deploy before this step |

### Outputs

| Name | Description |
|------|-------------|
| `changelog` | Changelog markdown for this release (the version section, without the top-level `# Changelog` heading) |
| `version` | Clean semver without any leading `v` or module tag-prefix (e.g. tag `msal-browser-v1.4.0` → `1.4.0`) |
| `module` | Name of the released module. `.` for a root module without a name. Empty with `github_app: true` when the tag is no version of an app; the other outputs are empty too |
| `module_dir` | Repo-relative directory of the released module (e.g. `lib/msal-browser`). `.` for the root module |

### Usage

```yaml
# .github/workflows/release.yml
name: Release

on:
  push:
    tags:
      - 'v?[0-9]+.[0-9]+.[0-9]+*'          # root module
      - '*-v?[0-9]+.[0-9]+.[0-9]+*'         # named module (e.g. msal-browser-1.4.0)

permissions:
  contents: write

jobs:
  release:
    name: Create GitHub release
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0   # chagg needs the full history

      - name: Generate release notes
        id: notes
        uses: codested/chagg-github-actions/release@0

      - name: Create GitHub release
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
          TAG: ${{ github.ref_name }}
          NOTES: ${{ steps.notes.outputs.changelog }}
        run: gh release create "$TAG" --title "$TAG" --notes "$NOTES"
```

The first tag chagg creates in a repository without a release is `0.1.0`, without `v`. Later tags follow the latest one, or `release.v-prefix` in `.chagg.yaml`. The patterns above match tags with and without `v`, so use them as they are; a pattern such as `v*` would miss `0.1.0`.

Pass outputs to a script through `env`, as above. Written into the script as `${{ … }}`, a backtick or `$(` in a change entry would run as a shell command.

#### Accessing outputs

```yaml
- name: Use version and module dir in a build step
  env:
    VERSION: ${{ steps.notes.outputs.version }}
    MODULE_DIR: ${{ steps.notes.outputs.module_dir }}
  run: echo "Building version $VERSION in $MODULE_DIR"
```

---

## `deploy` action

Tells chagg that a version is deployed (`POST /releases/{version}/deployments`). Use it as the last step of your deploy, in projects where **Your pipeline tells chagg when a deploy has finished** is on in chagg. The release then goes live (`deployment.deployed`), and its notes become public or are scheduled as the project's settings say. Until the report arrives, chagg shows the release as "Deploying".

A failed report shows a warning in the workflow and never fails your deploy.

The `auto_grant` input is gone: a deploy report never approves anything. Approvals happen in chagg (**Approve release**), or on their own in projects without deploy approval. Earlier versions of this action (also pinned ones such as 0.8.1) call the old route `/releases/{version}/deploy`, which chagg still accepts.

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `api_key` | yes, or `github_app` | | chagg project API key |
| `github_app` | no | `false` | Set to `true` to send with the [chagg GitHub App](#without-an-api-key) instead of an API key |
| `module` | with `github_app` and named modules | `.` | The deployed module (app), e.g. the `release` action's `module` output |
| `version` | yes | | The deployed version (e.g. the `release` action's `version` output); a leading `v` is accepted, other tag prefixes are not |
| `via` | no | `github-action` | What deployed it, shown on the release page (e.g. `fly-io`, `vercel`) |
| `api_url` | no | `https://api.chagg.dev` | chagg service base URL |

### Usage: deploy on the tag

```yaml
# .github/workflows/release.yml (after the release action, id: notes)
      - name: Deploy
        run: ./deploy.sh # your deploy

      - uses: codested/chagg-github-actions/deploy@0
        with:
          api_key: ${{ secrets.CHAGG_API_KEY }}
          version: ${{ steps.notes.outputs.version }}
```

### Usage: deploy after approval in chagg

The project's GitHub webhook in chagg subscribes to **Deployment approved** (same token requirements as for the `tag` action's webhook, see [Setup](#setup)). An owner or admin clicks **Approve release** (or **Run the deploy again**), and this workflow deploys the version:

```yaml
# .github/workflows/deploy.yml
name: Deploy
run-name: Deploy ${{ github.event.client_payload.release.version || inputs.version }}

on:
  repository_dispatch:
    types: [deployment-approved]
  workflow_dispatch:
    inputs:
      version:
        description: 'Version to deploy, as its tag is written, e.g. 1.4.0'
        required: true

permissions:
  contents: read

concurrency:
  group: deploy
  cancel-in-progress: false

jobs:
  deploy:
    # Monorepos: if: github.event_name != 'repository_dispatch' || github.event.client_payload.project.slug == 'api'
    runs-on: ubuntu-latest
    env:
      VERSION: ${{ github.event.client_payload.release.version || inputs.version }}
    steps:
      - uses: actions/checkout@v7
        with:
          ref: ${{ github.event.client_payload.release.tag || inputs.version }}
      - name: Deploy
        run: ./deploy.sh "$VERSION" # your deploy; the version reaches the shell through env
      - uses: codested/chagg-github-actions/deploy@0
        with:
          api_key: ${{ secrets.CHAGG_API_KEY }}
          version: ${{ env.VERSION }}
```

`client_payload.release.version` is the plain version (`1.4.0`), and `client_payload.release.tag` the Git tag of the release (`1.4.0`, `v1.4.0` or `api-1.4.0`).

---

## `sync` action

Uploads the full changelog history to chagg, with the images that change entries reference. Use it after rewriting entries of releases that are already out, or to fill a new chagg project. The `ci` and `release` actions only upload unreleased changes and the release being made. On the default branch, `sync` also tells chagg the commit, as `ci` does, so the unreleased changes can be released from chagg.

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `github_app` | | `false` | Set to `true` to send with the [chagg GitHub App](#without-an-api-key) instead of an API key |
| `api_key` | yes, without `github_app` or `api_keys` | | chagg project API key, stored as a secret |
| `api_keys` | | | One `module: key` line per module, for [several modules](#several-modules-in-one-repository) |
| `module` | no | every module with a key | Upload only this module |
| `github_token` | no | `github.token` | Token used to download chagg on a runner without `curl` |
| `api_url` | no | `https://api.chagg.dev` | chagg service base URL |

### Usage

```yaml
name: Sync changelog

on:
  workflow_dispatch:

jobs:
  sync:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0
      - uses: codested/chagg-github-actions/sync@0
        with:
          api_key: ${{ secrets.CHAGG_API_KEY }}
```

## Several modules in one repository

A module is an app of the repository with its own versions, and a project of its own on chagg.dev with its own API key (see [Several apps in one repository](https://chagg.dev/docs/multi-module)). Pass them as `api_keys`, one `module: key` line per module, in place of `api_key`:

```yaml
      - uses: codested/chagg-github-actions/ci@0
        with:
          api_keys: |
            api: ${{ secrets.CHAGG_API_KEY_API }}
            web: ${{ secrets.CHAGG_API_KEY_WEB }}
```

With `github_app: true` you name nothing: each module goes to the project it is connected to.

The names are the module names of `chagg config modules`. No other setup is needed:

- `ci` checks the entries of every module, previews the modules a pull request adds or changes entries of in one comment, and uploads each module to its own project.
- `release` finds the module by the tag prefix (the longest match wins), and writes the notes of, and uploads, only that module.
- `sync` uploads every module, or only the one named in `module`.

A module without a line is not uploaded. A name that is not a module of the repository fails the step. An empty key (a secret that isn't set) is skipped with a warning.

The `tag` and `deploy` actions work on one project each; see [Monorepos](#monorepos).

---

## `tag` action

> With the [chagg GitHub App](#without-an-api-key), chagg can create the tag itself: no workflow, webhook or token of your own.

Releases from chagg. When an owner or admin clicks **Release X.Y.Z** on the unreleased changes in chagg (or asks Claude to, through the chagg MCP server), chagg sends the webhook event `release.requested`. A webhook of type GitHub turns it into a `repository_dispatch` event of type `release-requested` in your repository. This action, in a workflow triggered by that event:

1. Checks that the event is for this workflow's chagg project (`project` input).
2. Checks out the commit the staging changes were uploaded from (`commit_sha` from the event), read-only and without keeping credentials in the checkout.
3. Checks that the commit is on the default branch.
4. Runs `chagg release --push <version>`, which creates the tag (with your tag prefix and `v` style) and pushes it. Only this push gets the `token`, through the environment of the one `git push`; it is never written to `.git/config`.

The pushed tag starts your existing tag-triggered release workflow (for example one using the [`release` action](#release-action)), which creates the GitHub release.

Each version is released once, and each commit gets one version. If the tag already points at the commit, the action does nothing and succeeds, so a repeated event is harmless. If the tag exists on another commit, or the commit already has another release tag of the module (`git tag --points-at`), it fails and changes nothing.

### Token

A tag pushed with the workflow's `GITHUB_TOKEN` does **not** start other workflows, so the release workflow would never run. Pass a token that can push tags instead:

- a fine-grained personal access token limited to the repository, with **Contents: read and write**, or
- a GitHub App installation token with the same permission (e.g. from `actions/create-github-app-token`).

Store it as a repository secret, e.g. `CHAGG_TOKEN`.

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `project` | yes | | Slug of the chagg project this workflow releases. A `release-requested` event for another project fails right away. |
| `token` | yes | | Token that pushes the tag (see above); used for the push only |
| `version` | no | `client_payload.releaseRequest.version` | Version to release, `X.Y.Z` |
| `commit_sha` | no | `client_payload.releaseRequest.commitSha` | Full SHA of the commit to tag |
| `branch` | no | repository default branch | The commit must be on this branch |
| `working_directory` | no | `.` | Directory of the chagg module to release (monorepos) |
| `github_token` | no | `github.token` | Token used for the read-only checkout |

### Outputs

| Name | Description |
|------|-------------|
| `tag` | The release tag, e.g. `1.4.0`, or `v1.4.0` in a repository whose tags have a `v` |
| `created` | `true` when the tag was pushed now, `false` when it already pointed at the commit |

### Usage

```yaml
# .github/workflows/release-request.yml
name: Release request

on:
  repository_dispatch:
    types: [release-requested]
  # Retry by hand, e.g. when the webhook delivery failed.
  workflow_dispatch:
    inputs:
      version:
        description: 'Version to release, e.g. 1.4.0'
        required: true
      commit_sha:
        description: 'Commit to tag (full SHA)'
        required: true

permissions:
  contents: read

concurrency:
  group: release-request
  cancel-in-progress: false

jobs:
  tag:
    runs-on: ubuntu-latest
    steps:
      - uses: codested/chagg-github-actions/tag@0
        with:
          project: my-app # the project's slug in chagg
          token: ${{ secrets.CHAGG_TOKEN }}
          version: ${{ github.event.client_payload.releaseRequest.version || inputs.version }}
          commit_sha: ${{ github.event.client_payload.releaseRequest.commitSha || inputs.commit_sha }}
```

`concurrency` makes two requests wait for each other instead of tagging at the same time.

#### Monorepos

Each module is its own chagg project, and every `release-requested` event reaches every workflow that listens for it. Add one workflow per module; its job runs only for its own project, and the action checks the project again:

```yaml
# .github/workflows/release-request-api.yml
name: Release request (api)

on:
  repository_dispatch:
    types: [release-requested]
  workflow_dispatch:
    inputs:
      version: { description: 'Version to release, e.g. 1.4.0', required: true }
      commit_sha: { description: 'Commit to tag (full SHA)', required: true }

permissions:
  contents: read

concurrency:
  group: release-request-api
  cancel-in-progress: false

jobs:
  tag:
    if: github.event_name != 'repository_dispatch' || github.event.client_payload.project.slug == 'api'
    runs-on: ubuntu-latest
    steps:
      - uses: codested/chagg-github-actions/tag@0
        with:
          project: api
          working_directory: services/api # the module's directory (its .changes/ and tag-prefix)
          token: ${{ secrets.CHAGG_TOKEN }}
          version: ${{ github.event.client_payload.releaseRequest.version || inputs.version }}
          commit_sha: ${{ github.event.client_payload.releaseRequest.commitSha || inputs.commit_sha }}
```

### Setup

1. Upload staging changes with the `ci` action and `api_key` on pushes to the default branch, so chagg knows the next version and the commit. Only the uploads of `ci` and `sync` tell chagg the commit.
2. Add the workflow above and the `CHAGG_TOKEN` secret.
3. In chagg, open the project's **Settings → Webhooks** and add a webhook of type **GitHub** with the repository URL (`https://github.com/<owner>/<repo>`), the event **Release requested**, and a token that can create `repository_dispatch` events. GitHub ties that to **Contents: read and write** on the repository (fine-grained token). chagg stores the token encrypted. The same webhook can also subscribe to **Deployment approved** for the [`deploy` action](#deploy-action).
4. In chagg, open **Settings → Publishing** and set **Who creates a new version?** to **You, with the Release button in chagg** (new projects start with developers tagging in Git).

Owners and admins see the **Release** button on the unreleased changes once the setting is on; until such a webhook exists, the button is disabled and links to the webhook setup. Details: [chagg.dev/docs/release-requests](https://chagg.dev/docs/release-requests).
