#!/usr/bin/env bash
# report-deployment.sh <version> <via> <api-url> — tell chagg that a version is
# deployed. Needs CHAGG_API_KEY, or CHAGG_GITHUB_APP=true and MODULE to get a
# token from the chagg GitHub App; only a job without "id-token: write" fails.
# chagg is not part of the deploy, so a failed report is a warning and never
# fails the workflow.
set -uo pipefail
# shellcheck source=scripts/app.sh
. "$(dirname "$0")/app.sh"

VERSION="${1:-}" VIA="${2:-}" API_URL="${3:-}"
if [ "${CHAGG_GITHUB_APP:-}" = true ] && [ -z "${CHAGG_API_KEY:-}" ] && [ -n "$VERSION" ]; then
  TOKEN_FILE=$(mktemp)
  code=0; CHAGG_API_URL="$API_URL" "$(dirname "$0")/ci-token.sh" "${MODULE:-.}" "$TOKEN_FILE" || code=$?
  CHAGG_API_KEY=$(< "$TOKEN_FILE")
  rm -f "$TOKEN_FILE"
  case "$code" in
    0) ;;
    1) exit 1 ;;
    4) app_warning "chagg deploy tracking failed" "The app '${MODULE:-.}' of this repository is not connected to a project in chagg, so the deployment of ${VERSION} was not reported. Connect it, or name another app with the module input."; exit 0 ;;
    *) exit 0 ;;
  esac
fi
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
