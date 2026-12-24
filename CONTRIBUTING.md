# Contributing to chagg-github-actions

Thanks for considering a contribution! Here's how to get started.

## Getting started

1. Fork the repo and clone it locally.
2. The actions are composite actions with scripts in `scripts/` — no build step required.

## Making changes

- Keep PRs focused — one logical change per PR.
- Each action is an `action.yml` in its own directory; what it does is in `scripts/`.
- Run `tests/run.sh` (it needs chagg, jq, node and python3) and `shellcheck -x scripts/*.sh tests/run.sh`. CI also runs the actions on this repository.

## Using a newer chagg release

Run `scripts/update-chagg.sh <version>` (it needs `gh`, logged in) and commit `scripts/chagg-checksums.txt`. The file holds the version and the checksums, and is the only place to change: with a version edited by hand, the checksums no longer match and CI fails on every operating system.

## Pull requests

- Open a PR against `main`.
- Assign **@bitionaire** if you'd like a review.
- Describe *what* changed and *why*.

## Reporting bugs & requesting features

Use [GitHub Issues](https://github.com/codested/chagg-github-actions/issues).

## Code of conduct

See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). Short version: be respectful, stay on topic, keep it about the code.
