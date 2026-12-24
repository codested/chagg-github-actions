---
bump: minor
---

# The actions run without the GitHub CLI

A self-hosted runner needs only `bash`, `git`, `curl` and `jq`. If one is missing, the step names it. Where release downloads are blocked, the actions use a `chagg` installed on the runner, as long as it is the exact version they expect (Linux and macOS).
