---
bump: patch
---

# The actions fetch the history they need

With the default checkout of `actions/checkout`, chagg saw only part of the Git history and could put changes into the wrong release, or the pull request check failed. The `ci`, `release` and `sync` actions now fetch the rest of the history when they need it. `fetch-depth: 0` is still faster.
