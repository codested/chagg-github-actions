---
bump: minor
---

# Release from chagg with the tag action

The new `tag` action tags the commit an admin released from chagg and pushes the tag, which starts the repository's tag-triggered release workflow. Use it in a workflow triggered by `repository_dispatch` of type `release-requested` (the chagg webhook event `release.requested`, sent by a GitHub webhook). It needs a token that can push tags (`CHAGG_TOKEN`), since tags pushed with `GITHUB_TOKEN` don't start other workflows. The required `project` input names the chagg project the workflow releases, so each module of a monorepo has its own workflow. A version is tagged once and a commit gets one version: a repeated request for a tag already on the commit does nothing, a tag on another commit is never moved, and a commit that already has a release tag is refused. The checkout is read-only; the token is only handed to the push.

The `ci` action now uses chagg 0.15.0, so staging uploads include the next version, and on the default branch it sends the commit SHA along, so chagg knows which commit to release.
