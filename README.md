# chagg-github-actions

GitHub Actions for [chagg](https://github.com/codested/chagg) — the release-note workflow tool that collects change entries in `.changes/` and generates changelogs from them.

| Action | Path | Purpose |
|--------|------|---------|
| CI     | `codested/chagg-github-actions/ci` | Validate entries, preview on PRs, upload staging changes to chagg |
| Release | `codested/chagg-github-actions/release` | Generate changelog output for a release tag |
| Deploy | `codested/chagg-github-actions/deploy` | Mark a release as deployed in chagg |
| Sync | `codested/chagg-github-actions/sync` | Upload the full changelog history to chagg |
| Tag | `codested/chagg-github-actions/tag` | Tag the commit an admin released from chagg and push the tag |

---

## `ci` action

Runs on every push / pull request to keep change entries tidy and visible.

**What it does**

- **On pull requests** — validates only the new `.changes/` files introduced by the PR (so pre-existing issues don't block unrelated work), then posts (or updates) a sticky PR comment showing the full staging changelog preview. If no change entries were added, a warning comment is posted instead.
- **On default-branch pushes** — validates all change entries.
- **With `api_key`, on pushes** — uploads the staging changes to chagg. The upload carries the next version chagg computes (`next_version`, chagg CLI 0.15.0 and later) and, on the default branch only, the commit it ran on (`commit_sha`). An admin can release exactly that commit from chagg; see the [`tag` action](#tag-action).

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `github_token` | no | `github.token` | Token used to post / update PR comments |
| `pr_comment` | no | `true` | Set to `false` to disable the PR comment |
| `api_key` | no | | chagg project API key; when set, staging changes are uploaded on pushes |
| `api_url` | no | `https://api.chagg.dev` | chagg service base URL |

### Permissions

The workflow needs `pull-requests: write` to post PR comments.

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
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0   # required so chagg can walk history

      - uses: codested/chagg-github-actions/ci@v0.1.0
```

---

## `release` action

Runs when a semver tag is pushed. Generates release notes and exposes them (and the clean version number) as outputs.

**What it does**

1. Downloads chagg.
2. Runs `chagg generate -n 1 --no-show-staging` to produce the changelog for the version that was just tagged.
3. Exposes the markdown, the clean version string, and the module directory as outputs.

> **Important:** the calling workflow must check out the repository with `fetch-depth: 0`. chagg needs the full git history to assign change entries to their correct release version.

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `github_token` | no | `github.token` | Token passed to chagg download step |

### Outputs

| Name | Description |
|------|-------------|
| `changelog` | Changelog markdown for this release (the version section, without the top-level `# Changelog` heading) |
| `version` | Clean semver without any leading `v` or module tag-prefix (e.g. tag `msal-browser-v1.4.0` → `1.4.0`) |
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
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0   # required

      - name: Generate release notes
        id: notes
        uses: codested/chagg-github-actions/release@v0.1.0

      - name: Create GitHub release
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        run: |
          gh release create "${{ github.ref_name }}" \
            --title "${{ github.ref_name }}" \
            --notes "${{ steps.notes.outputs.changelog }}"
```

#### Accessing outputs

```yaml
- name: Use version in a build step
  run: echo "Building version ${{ steps.notes.outputs.version }}"

- name: Use module dir
  run: echo "Module lives at ${{ steps.notes.outputs.module_dir }}"
```

---

## `sync` action

Uploads the full changelog history to chagg, with the images that change entries reference. Use it after rewriting entries of releases that are already out, or to fill a new chagg project. The `ci` and `release` actions only upload unreleased changes and the release being made.

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `api_key` | yes | | chagg project API key, stored as a secret |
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

## Multi-module repositories

Both actions support monorepos automatically via `chagg config modules`. Each module is identified by its `.changes/` directory and `tag-prefix` from `.chagg.yaml`. No extra configuration is required — chagg resolves modules from the repository layout.

For the `release` action, the action determines which module is being released by finding the module whose `tag-prefix` is a prefix of the pushed tag (longest match wins), then strips that prefix (and any leading `v`) to produce the clean `version` output.

---

## `tag` action

Releases from chagg. When an admin clicks **Release X.Y.Z** on the staging changes in chagg (or asks Claude to, through the chagg MCP server), chagg sends the webhook event `release.requested`. A webhook of type GitHub turns it into a `repository_dispatch` event of type `release-requested` in your repository. This action, in a workflow triggered by that event:

1. Checks out the commit the staging changes were uploaded from (`commit_sha` from the event).
2. Checks that the commit is on the default branch.
3. Runs `chagg release --push <version>`, which creates the tag (with your tag prefix and `v` style) and pushes it.

The pushed tag starts your existing tag-triggered release workflow (for example one using the [`release` action](#release-action)), which creates the GitHub release.

Each version is released once. If the tag already points at the commit, the action does nothing and succeeds, so a repeated event is harmless. If the tag exists on another commit, it fails and changes nothing.

### Token

A tag pushed with the workflow's `GITHUB_TOKEN` does **not** start other workflows, so the release workflow would never run. Pass a token that can push tags instead:

- a fine-grained personal access token limited to the repository, with **Contents: read and write**, or
- a GitHub App installation token with the same permission (e.g. from `actions/create-github-app-token`).

Store it as a repository secret, e.g. `CHAGG_TOKEN`.

### Inputs

| Name | Required | Default | Description |
|------|----------|---------|-------------|
| `token` | yes | | Token that checks out and pushes the tag (see above) |
| `version` | no | `client_payload.releaseRequest.version` | Version to release, `X.Y.Z` |
| `commit_sha` | no | `client_payload.releaseRequest.commitSha` | Full SHA of the commit to tag |
| `branch` | no | repository default branch | The commit must be on this branch |
| `working_directory` | no | `.` | Directory of the chagg module to release (monorepos) |
| `github_token` | no | `github.token` | Token used to download chagg |

### Outputs

| Name | Description |
|------|-------------|
| `tag` | The release tag, e.g. `v1.4.0` |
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
          token: ${{ secrets.CHAGG_TOKEN }}
          version: ${{ github.event.client_payload.releaseRequest.version || inputs.version }}
          commit_sha: ${{ github.event.client_payload.releaseRequest.commitSha || inputs.commit_sha }}
```

### Setup

1. Upload staging changes with the `ci` action and `api_key` on pushes to the default branch, so chagg knows the next version and the commit.
2. Add the workflow above and the `CHAGG_TOKEN` secret.
3. In chagg, open the project's **Webhooks**, add a webhook of type **GitHub** with the repository URL (`https://github.com/<owner>/<repo>`), a token that may create repository dispatch events (fine-grained: **Contents: read and write**), and the event **Release requested**.

The **Release** button appears on the staging changes for admins once such a webhook exists. Details: [chagg.dev/docs/release-requests](https://chagg.dev/docs/release-requests).
