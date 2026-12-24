---
bump: patch
---

# Pull requests from forks pass the CI action

The `ci` action failed on pull requests from forks and from Dependabot, because their token may not write the preview comment. The comment is now skipped with a notice, and the preview is in the summary of the run. The entries are checked as before.
