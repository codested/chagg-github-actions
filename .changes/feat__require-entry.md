---
bump: minor
---

# The ci action can require a change entry

With `require_entry: true`, a pull request that neither adds nor changes a change entry fails. It is off by default. A pull request with one of the `skip_labels` (default `no-changelog`) passes without an entry.
