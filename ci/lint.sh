#!/usr/bin/env bash
# Lint the repo: shellcheck (warning level) on every shell script, and a strict JSON parse of every
# feature metadata file and test scenario file.
#
# Usage: ci/lint.sh
# Needs shellcheck 0.11.0 exactly (so every CI system gives the same verdict) and jq.
set -euo pipefail

SHELLCHECK_VERSION="0.11.0"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

fail() {
    echo "ci/lint.sh: $*" >&2
    exit 1
}

command -v shellcheck >/dev/null || fail "shellcheck ${SHELLCHECK_VERSION} not found (see README, Development)"
actual_version="$(shellcheck --version | sed -n 's/^version: //p')"
[ "${actual_version}" = "${SHELLCHECK_VERSION}" ] \
    || fail "shellcheck ${SHELLCHECK_VERSION} required, found ${actual_version:-unknown} (see README, Development)"
command -v jq >/dev/null || fail "jq not found"

status=0

# SC2012 (info) fires on `ls | wc -l` in the install scripts, so the gate is warning level.
shellcheck --severity=warning src/*/install.sh test/*/*.sh ci/*.sh || status=1

# jq is stricter than the JSON5 parser the devcontainer CLI uses, which keeps the files plain JSON.
for json_file in src/*/devcontainer-feature.json test/*/scenarios.json; do
    jq empty "${json_file}" || { echo "ci/lint.sh: invalid JSON: ${json_file}" >&2; status=1; }
done

[ "${status}" -eq 0 ] || fail "lint failed"
