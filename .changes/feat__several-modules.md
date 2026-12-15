---
bump: minor
---

# Several modules in one repository

The `ci`, `release` and `sync` actions work in repositories with several chagg modules, where they used to fail. Pass `api_keys` with one `module: key` line per module, and each module goes to its own chagg project. The pull request comment covers every module the pull request adds entries to, and a release uploads only the module its tag belongs to. The `release` action also takes a `tag`, for workflows that make the tag themselves.
