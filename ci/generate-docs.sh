#!/usr/bin/env bash
# Regenerate src/<feature>/README.md from each devcontainer-feature.json (and src/<feature>/NOTES.md, if any).
# The READMEs are generated: put hand-written text in NOTES.md, never in the README itself.
#
# Usage: ci/generate-docs.sh      Needs the pinned devcontainer CLI (`npm ci`). Needs no Docker.
# Run it after changing any devcontainer-feature.json, then commit the result; ci/check-docs.sh fails otherwise.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

if [ ! -x node_modules/.bin/devcontainer ]; then
    echo "ci/generate-docs.sh: devcontainer CLI not installed, run 'npm ci' first" >&2
    exit 1
fi

# -p must be src: with -p . the CLI scans the wrong directory, writes nothing and still exits 0.
# The CLI lowercases the OCI refs it writes, so the owner spelling here only has to match the committed READMEs.
if ! npx --no-install devcontainer features generate-docs -p src \
    -n segFallt/dev-container-features --github-owner segFallt --github-repo dev-container-features; then
    echo "ci/generate-docs.sh: generate-docs failed" >&2
    exit 1
fi
