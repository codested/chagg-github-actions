#!/usr/bin/env python3
"""fake_chagg.py <port> <log>: stands in for chagg in the CI job that runs the
actions with a real ID token of GitHub. Logs one line per request: "token
<module>" for an exchange whose token is for this server and this repository,
else "<path> <releases>".
"""
import base64
import http.server
import json
import os
import sys

PORT, LOG = int(sys.argv[1]), sys.argv[2]


class Chagg(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        answer = {}
        if self.path == "/auth/github-actions":
            doc = json.loads(body)
            part = doc["token"].split(".")[1]
            claims = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))
            wanted = {
                "iss": "https://token.actions.githubusercontent.com",
                "aud": f"http://127.0.0.1:{PORT}",
                "repository": os.environ["GITHUB_REPOSITORY"],
            }
            wrong = [name for name, value in wanted.items() if claims.get(name) != value]
            line = f"wrong {wrong}" if wrong else f"token {doc['module']}"
            answer = {"token": "chagg_ci_test"}
        elif self.headers["Authorization"] != "Bearer chagg_ci_test":
            line = f"unauthorized {self.path}"
        elif self.path == "/changelogs":
            line = f"{self.path} {len(json.loads(body)['groups'])}"
        else:
            line = self.path
        with open(LOG, "a") as log:
            print(line, file=log)
        data = json.dumps(answer).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


http.server.HTTPServer(("127.0.0.1", PORT), Chagg).serve_forever()
