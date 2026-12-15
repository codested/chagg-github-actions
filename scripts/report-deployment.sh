#!/usr/bin/env bash
# report-deployment.sh <version> <via> <api-url> — tell chagg that a version is
# deployed. Needs CHAGG_API_KEY. chagg is not part of the deploy, so a failed
# report is a warning and never fails the workflow.
set -uo pipefail

VERSION="${1:-}" VIA="${2:-}" API_URL="${3:-}"
if [ -z "$VERSION" ] || [ -z "${CHAGG_API_KEY:-}" ]; then
  echo "::warning title=chagg deploy tracking failed::The version or the API key is empty. Is the secret set? The workflow continues."
  exit 0
fi

RESPONSE=$(mktemp)
HTTP_CODE=$(curl -sS -o "$RESPONSE" -w '%{http_code}' --max-time 60 \
  -X POST \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer ${CHAGG_API_KEY}" \
  -d "$(jq -cn --arg via "$VIA" '{via: $via}')" \
  "${API_URL}/releases/${VERSION}/deployments") || HTTP_CODE="000"

if [ "$HTTP_CODE" -ge 200 ] && [ "$HTTP_CODE" -lt 300 ]; then
  echo "Reported the deployment of ${VERSION} (via: ${VIA})"
else
  echo "::warning title=chagg deploy tracking failed::Could not report the deployment of ${VERSION} (HTTP $HTTP_CODE). The workflow continues."
  cat "$RESPONSE" 2>/dev/null || true
fi
rm -f "$RESPONSE"
exit 0
