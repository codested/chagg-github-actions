#!/usr/bin/env bash
# ci-token.sh <module> <file> — get a chagg token for one module (app) of this
# repository, without an API key: GitHub says which repository the job belongs
# to, and chagg answers with a token that is valid for 15 minutes and for the
# module's project only. The token goes to <file>, never to the log.
#
# Environment:
#   CHAGG_API_URL  chagg service base URL
#   ACTIONS_ID_TOKEN_REQUEST_URL, ACTIONS_ID_TOKEN_REQUEST_TOKEN  set by GitHub
#   in a job with "id-token: write"
#
# Exit codes: 0 there is a token; 1 the workflow is wrong; 3 no token, and
# chagg or GitHub is the reason (a warning was shown); 4 the module isn't
# connected to a project in chagg (nothing shown, the caller knows more).
set -euo pipefail
# shellcheck source=scripts/app.sh
. "$(dirname "$0")/app.sh"

MODULE="${1:?usage: ci-token.sh <module> <file>}"
FILE="${2:?usage: ci-token.sh <module> <file>}"
API_URL="${CHAGG_API_URL:?CHAGG_API_URL must be set}"
API_URL="${API_URL%/}"

if [ -z "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ] || [ -z "${ACTIONS_ID_TOKEN_REQUEST_TOKEN:-}" ]; then
  echo "::error title=chagg::github_app: true needs an ID token. Add \`id-token: write\` to this job's permissions. Keep the others the job needs there too, such as \`contents: read\`: those not named are off."
  exit 1
fi

unavailable() { app_warning "chagg upload skipped" "$1 The workflow continues."; exit 3; }

for tool in curl jq; do
  command -v "$tool" > /dev/null || unavailable "This runner has no \`$tool\`. Install it, or choose another runner."
done

# The tokens reach curl through its standard input: other processes of the
# runner can read arguments.
AUDIENCE=$(jq -rn --arg url "$API_URL" '$url | @uri')
ID_TOKEN=$(printf 'Authorization: Bearer %s\n' "$ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
  | curl -fsS --retry 3 --max-time 30 -H @- "${ACTIONS_ID_TOKEN_REQUEST_URL}&audience=${AUDIENCE}" \
  | jq -er '.value') || unavailable "GitHub gave this job no ID token."
echo "::add-mask::$ID_TOKEN"

RESPONSE=$(mktemp)
trap 'rm -f "$RESPONSE"' EXIT
HTTP_CODE=$(ID_TOKEN="$ID_TOKEN" jq -cn --arg module "$MODULE" '{token: env.ID_TOKEN, module: $module}' \
  | curl -sS -o "$RESPONSE" -w '%{http_code}' --max-time 30 \
    -X POST -H 'Content-Type: application/json' --data-binary @- \
    "${API_URL}/auth/github-actions") || HTTP_CODE=000

if [[ "$HTTP_CODE" == 2?? ]]; then
  TOKEN=$(jq -er '.token | strings | select(test("^[A-Za-z0-9._~+/=-]+$"))' "$RESPONSE") \
    || unavailable "chagg answered without a token."
  echo "::add-mask::$TOKEN"
  (umask 077; printf '%s' "$TOKEN" > "$FILE")
  exit 0
fi

CODE=$(jq -r '.code? // empty | strings' "$RESPONSE" 2> /dev/null || true)
MESSAGE=$(jq -r '.message? // .error? // empty | strings' "$RESPONSE" 2> /dev/null || true)
case "$CODE" in
  not_connected) exit 4 ;;
  event_not_allowed)
    unavailable "chagg takes no uploads from a workflow started by '${GITHUB_EVENT_NAME:-this event}'. Use push or workflow_dispatch." ;;
  github_suspended)
    unavailable "The chagg GitHub App is suspended for this repository. chagg catches up when it is active again." ;;
esac
[ "$HTTP_CODE" != 000 ] || unavailable "chagg can't be reached at ${API_URL}."
unavailable "chagg refused this workflow (HTTP ${HTTP_CODE}${CODE:+, $CODE})${MESSAGE:+: $MESSAGE}."
