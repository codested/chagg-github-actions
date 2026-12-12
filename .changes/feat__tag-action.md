---
bump: minor
---

# Release from chagg with the tag action

The new `tag` action tags the commit an admin released from chagg and pushes the tag, which starts the repository's tag-triggered release workflow. Use it in a workflow triggered by `repository_dispatch` of type `release-requested` (the chagg webhook event `release.requested`, sent by a GitHub webhook). It needs a token that can push tags (`CHAGG_TOKEN`), since tags pushed with `GITHUB_TOKEN` don't start other workflows. A version is tagged once: a repeated request for a tag already on the commit does nothing, and a tag on another commit is never moved.

The `ci` action now uses chagg 0.15.0, so staging uploads include the next version, and on the default branch it sends the commit SHA along, so chagg knows which commit to release.
