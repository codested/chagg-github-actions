---
bump: patch
---

# Safer handling of release notes in the release action

Text in a change entry can no longer end the `changelog` output of the `release` action early or set other outputs. The README examples pass outputs to scripts through `env`: if your workflow puts `${{ steps.notes.outputs.changelog }}` directly into a `run` script, change it the same way, because a backtick in a change entry would run as a command.

The actions of GitHub that `ci` and `tag` use are pinned to a commit.
