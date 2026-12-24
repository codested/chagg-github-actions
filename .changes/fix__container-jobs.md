---
bump: patch
---

# The actions work in container jobs

In a job with `container:`, every step failed because the actions looked for their scripts outside the container.
