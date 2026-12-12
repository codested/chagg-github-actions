# Releases never fail because chagg is down

Uploading changelogs and marking a release as deployed report a warning and let the workflow continue when the chagg service is unreachable or rejects the API key. The key reaches curl through an environment variable instead of being pasted into the script.
