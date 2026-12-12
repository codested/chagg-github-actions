#!/usr/bin/env bash
# upload-changelog.sh — upload a chagg changelog JSON file to chagg-service.
#
# Usage:
#   CHAGG_API_KEY=... upload-changelog.sh <json-file> <api-url>
#
# The chagg service is a convenience, not part of the release itself: when it
# is unreachable or rejects the upload, this script reports a warning and exits
# 0, so a release or deploy never fails because of it.
set -uo pipefail

JSON_FILE="${1:?usage: upload-changelog.sh <json-file> <api-url>}"
API_URL="${2:?usage: upload-changelog.sh <json-file> <api-url>}"
: "${CHAGG_API_KEY:?CHAGG_API_KEY must be set}"

RESPONSE=$(mktemp)
HTTP_CODE=$(curl -sS -o "$RESPONSE" -w '%{http_code}' --max-time 60 \
  -X POST \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer ${CHAGG_API_KEY}" \
  --data @"$JSON_FILE" \
  "${API_URL}/changelogs") || HTTP_CODE="000"

if [ "$HTTP_CODE" -ge 200 ] && [ "$HTTP_CODE" -lt 300 ]; then
  echo "Uploaded changelog to ${API_URL}"
else
  echo "::warning title=chagg upload failed::Could not upload the changelog to ${API_URL} (HTTP ${HTTP_CODE}). The workflow continues."
  cat "$RESPONSE" 2>/dev/null || true
fi
rm -f "$RESPONSE"
exit 0
