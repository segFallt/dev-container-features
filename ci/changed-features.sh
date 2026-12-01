#!/usr/bin/env bash
# Print the ids of the features whose tests a change can affect, one per line, for ci/test.sh --changed-since.
# This is the only place that decides which features a change affects.
#
# Usage: ci/changed-features.sh <base-ref>
# Compares <base-ref> with HEAD:
#   - a base ref of all zeros (no previous commit): every feature (testing everything is the safe default,
#     unlike ci/check-version-bump.sh, which passes there)
#   - a change to a shared test input (SHARED_INPUTS below): every feature
#   - otherwise each feature with a changed file under src/<id>/ or test/<id>/, except src/<id>/README.md
#     and src/<id>/NOTES.md directly inside the feature (generated / docs only, as in check-version-bump.sh)
# Only features that exist at HEAD (src/<id>/devcontainer-feature.json) are printed, so a removed feature never
# reaches the test runner. Nothing printed means nothing to test. The log line goes to stderr, stdout is the id list.
# Needs git. Exits non-zero if the base ref is unknown (a shallow clone needs full history, GIT_DEPTH 0 in CI).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

# Shared test inputs: files outside src/<id>/ and test/<id>/ that change how every feature is built or tested,
# so a change to one of them tests every feature. Add a file here when it does that (the test runner and its
# dependencies, the CI definition, the line endings of the *.sh test scripts), not for docs or other ci/ scripts.
# test/_global/ scenarios do not exist today and the devcontainer CLI skips global scenarios when --features is
# passed, so a rule is needed here if one is ever added.
SHARED_INPUTS=(
    ci/test.sh
    ci/changed-features.sh
    package.json
    package-lock.json
    .gitlab-ci.yml
    .gitattributes
)
SHARED_MARKER="@shared"

fail() {
    echo "ci/changed-features.sh: $*" >&2
    exit 1
}

[ "$#" -eq 1 ] || fail "usage: ci/changed-features.sh <base-ref>"
base_ref="$1"

# True if <id> is a feature at HEAD, i.e. src/<id>/devcontainer-feature.json exists there.
is_feature() {
    git cat-file -e "HEAD:src/$1/devcontainer-feature.json" 2>/dev/null
}

# Every feature at HEAD, sorted. -z keeps odd directory names intact; a plain file under src/ has no metadata file.
all_features() {
    git ls-tree -z --name-only HEAD src/ | while IFS= read -r -d '' path; do
        if is_feature "${path#src/}"; then echo "${path#src/}"; fi
    done | LC_ALL=C sort
}

# Logs what was decided, so a pipeline log shows it, then prints the ids (stdin) as the result.
report() {
    local reason="$1" ids
    ids="$(cat)"
    echo "ci/changed-features.sh: ${reason}, features to test: $(printf '%s' "${ids:-none}" | tr '\n' ' ')" >&2
    [ -z "${ids}" ] || echo "${ids}"
}

if [[ "${base_ref}" =~ ^0+$ ]]; then
    all_features | report "base ref is all zeros (no previous commit), testing everything"
    exit 0
fi
git rev-parse --verify --quiet "${base_ref}^{commit}" >/dev/null \
    || fail "base ref '${base_ref}' not found (is the clone shallow? CI needs full history)"

# One line per changed file: the shared marker, or the id of the feature the file belongs to. Files that
# select nothing print nothing. -z: without it git C-quotes names with non-ASCII bytes, quotes or backslashes,
# the id is then parsed wrongly and a change to such a file would be missed.
selected="$(
    git diff -z --name-only --no-renames "${base_ref}" HEAD | while IFS= read -r -d '' path; do
        for shared in "${SHARED_INPUTS[@]}"; do
            if [ "${path}" = "${shared}" ]; then
                echo "${SHARED_MARKER}"
                continue 2
            fi
        done
        case "${path}" in src/*/* | test/*/*) ;; *) continue ;; esac
        rest="${path#*/}"
        if [[ "${path}" == src/* ]]; then
            case "${rest#*/}" in README.md | NOTES.md) continue ;; esac
        fi
        echo "${rest%%/*}"
    done | LC_ALL=C sort -u
)"

if grep -qxF -- "${SHARED_MARKER}" <<<"${selected}"; then
    all_features | report "${base_ref}..HEAD changed a shared test input, testing everything"
else
    # Keep only the ids that are features at HEAD (drops removed features and test/_global).
    while IFS= read -r id; do
        if [ -n "${id}" ] && is_feature "${id}"; then echo "${id}"; fi
    done <<<"${selected}" | report "compared ${base_ref}..HEAD"
fi
