#!/usr/bin/env python3
"""workflows.py <dir>: write chagg-sync.yml, as chagg adds it to a repository,
to <dir> once per kind of repository (branch, runner, comments), and check which
tags start it. The files go through actionlint afterwards.
"""
import json
import pathlib
import re
import sys

TEMPLATE = (pathlib.Path(__file__).parent / "workflows" / "chagg-sync.yml").read_text()


def scalar(value):
    """A YAML string that no name can break out of."""
    return "'" + value.replace("'", "''") + "'"


def branch_filter(name):
    """A branch filter is a pattern: + and a leading ! mean something."""
    escaped = name.replace("+", "\\+")
    return "\\" + escaped if escaped.startswith("!") else escaped


def runner(value):
    # JSON is YAML; it covers lists and {group, labels}.
    return scalar(value) if isinstance(value, str) else json.dumps(value)


def render(branch="main", runs_on="ubuntu-latest", comment=False):
    text = TEMPLATE.replace("branches: ['main']", f"branches: [{scalar(branch_filter(branch))}]")
    text = text.replace("runs-on: 'ubuntu-latest'", f"runs-on: {runner(runs_on)}")
    if comment:
        text = text.replace("pr_comment: false", "pr_comment: true")
        text = text.replace("id-token: write\n", "id-token: write\n      pull-requests: write\n", 1)
    return text


VARIANTS = {
    "default": {},
    "comment": {"comment": True},
    "branch-slash": {"branch": "release/2.x"},
    "branch-number": {"branch": "1.0"},
    "branch-word": {"branch": "on"},
    "branch-quote": {"branch": "it's-#1"},
    "branch-plus": {"branch": "c++"},
    "branch-bang": {"branch": "!main"},
    "runner-list": {"runs_on": ["self-hosted", "linux", "x64"]},
    "runner-group": {"runs_on": {"group": "builders", "labels": ["linux", "x64"]}},
    "runner-label": {"runs_on": "blacksmith-2vcpu-ubuntu-2404"},
    "runner-arm": {"runs_on": "ubuntu-24.04-arm"},
    "runner-variable": {"runs_on": "${{ vars.RUNNER }}"},
}


def matches(pattern, name):
    """GitHub's filter patterns, as far as the file uses them: ** is anything, *
    anything but a slash, + repeats what is before it."""
    out, i = "", 0
    while i < len(pattern):
        if pattern.startswith("**", i):
            out, i = out + ".*", i + 2
        elif pattern[i] == "*":
            out, i = out + "[^/]*", i + 1
        elif pattern[i] == "[":
            end = pattern.index("]", i)
            out, i = out + pattern[i : end + 1], end + 1
        elif pattern[i] == "+":
            out, i = out + "+", i + 1
        else:
            out, i = out + re.escape(pattern[i]), i + 1
    return re.fullmatch(out, name) is not None


def main():
    target = pathlib.Path(sys.argv[1])
    target.mkdir(parents=True, exist_ok=True)
    for name, options in VARIANTS.items():
        (target / f"{name}.yml").write_text(render(**options))

    patterns = re.findall(r"'([^']+)'", re.search(r"tags: \[(.*)\]", TEMPLATE).group(1))
    starts = ["v1.2.3", "1.2.3", "10.20.30", "web-1.2.3", "web-eu-v1.2.3", "pkg/v1.2.3", "web-1.2.3-rc.1", "v2.0.0-beta.1"]
    ignored = ["debug/x-abc", "v1", "v1.2", "web-1", "latest"]
    wrong = [t for t in starts if not any(matches(p, t) for p in patterns)]
    wrong += [t for t in ignored if any(matches(p, t) for p in patterns)]
    if wrong:
        sys.exit(f"wrong tag filter for: {', '.join(wrong)}")
    print(f"{len(VARIANTS)} files")


if __name__ == "__main__":
    main()
