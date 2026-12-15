---
bump: patch
---

# A changed entry counts as a change entry

A pull request that only changes an existing entry no longer gets the "No change entries detected" warning from the `ci` action. The changed entry is validated and its module shows in the preview. An entry that only moved to another folder does not count.
