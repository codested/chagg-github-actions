---
bump: patch
---

# README covers the release flow and the deploy action

The README explains how the actions fit the three steps of the chagg release flow (version, live, notes), with the webhook events and GitHub dispatch types: `release.requested` as `release-requested` for the `tag` action and `deployment.approved` as `deployment-approved` for a deploy workflow. It documents the `deploy` action with a workflow for deploying on the tag and one for deploying after approval in chagg, and the `release` action's `api_key`, `api_url` and `auto_deploy` inputs. The `tag` action setup names the new **Release button** setting in **Settings → Publishing**.
