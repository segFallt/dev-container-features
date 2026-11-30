#!/usr/bin/env bash
# Fail if any src/<feature>/README.md is missing or differs from what ci/generate-docs.sh produces.
# The check judges by the result, not by the CLI's exit code: generate-docs exits 0 even when it
# fails or writes nothing.
#
# Usage: ci/check-docs.sh         Needs the pinned devcontainer CLI (`npm ci`) and git.
# It compares against the committed state, so commit your regenerated READMEs before running it.
# On failure the regenerated files are left in the working tree (that is the fix, in a local run:
# review them, then commit).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

fail() {
    echo "ci/check-docs.sh: $*" >&2
    exit 1
}

# Lists every feature directory without a README and fails if there is one.
require_readmes() {
    local feature_dir missing=0
    for feature_dir in src/*/; do
        if [ ! -f "${feature_dir}README.md" ]; then
            echo "missing ${feature_dir}README.md" >&2
            missing=1
        fi
    done
    [ "${missing}" -eq 0 ] || fail "README missing, run ci/generate-docs.sh and commit"
}

command -v git >/dev/null || fail "git not found"
[ -n "$(find src -mindepth 1 -maxdepth 1 -type d)" ] || fail "no feature directories under src/"

# Before generating: generate-docs would recreate a deleted README and hide it from the diff below.
require_readmes
ci/generate-docs.sh
# After generating: catches a feature the CLI silently skipped.
require_readmes

# Only READMEs are judged, so an uncommitted devcontainer-feature.json edit does not itself fail the check.
# Pathspecs are git globs, so this also covers a brand-new (untracked) README.
readmes=(':(glob)src/*/README.md')
if [ -n "$(git status --porcelain -- "${readmes[@]}")" ]; then
    git status --short -- "${readmes[@]}" >&2
    git --no-pager diff -- "${readmes[@]}" >&2
    fail "feature READMEs are out of date, run ci/generate-docs.sh and commit"
fi
