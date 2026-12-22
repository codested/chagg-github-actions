---
bump: patch
---

# The actions work on Windows and macOS runners, and check the chagg download

Installing chagg failed on Windows and macOS runners because the actions looked for files that chagg releases don't have. Both work now, on x64 and ARM64.

The actions also compare the chagg download with a checksum stored in the actions themselves, and stop when it differs. This includes the `tag` action, which handles the token that pushes your tags.
