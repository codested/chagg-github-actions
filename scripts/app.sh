# app.sh — sourced by the scripts that send with the chagg GitHub App.
# shellcheck shell=bash

# one_line makes text from outside safe for a workflow command: it stays on its
# line, and % starts no escape.
one_line() { tr '\r\n' '  ' <<< "$1" | sed -e 's/%/%25/g' -e 's/ *$//'; }

# annotate notice|warning <title> <text>
annotate() { echo "::$1 title=$2::$(one_line "$3")"; }

# summarize <text> adds a line to the summary of the run.
summarize() {
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] || printf '%s\n\n' "$(one_line "$1" | sed 's/%25/%/g')" >> "$GITHUB_STEP_SUMMARY"
}

# app_warning <title> <text>: chagg is not part of the job, so a problem with it
# is a warning, also in the summary, where more people see it.
app_warning() { annotate warning "$1" "$2"; summarize "**$1:** $2"; }
