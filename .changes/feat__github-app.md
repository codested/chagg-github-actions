---
bump: minor
---

# Send notes to chagg without an API key

Connect your repository to chagg with the chagg GitHub App, then set `github_app: true` in the `ci`, `release`, `sync` and `deploy` actions and give the job `id-token: write`. There is no secret to store, and it works for one app and for several. API keys keep working; move one workflow at a time.
