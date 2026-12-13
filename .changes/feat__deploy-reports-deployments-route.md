---
bump: minor
---

# The deploy action reports to the deployments route

The `deploy` action reports to `POST /releases/{version}/deployments` and sends only `via`; its `auto_grant` input is gone, since a deploy report never approves anything. The `release` action's `auto_deploy` reports to the same route, without `autoGrant`. chagg still accepts the old `/releases/{version}/deploy` route, so pinned versions keep working.
