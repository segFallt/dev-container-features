#!/usr/bin/env bash
# Self-test for ci/check-version-bump.sh: builds a throwaway git repo and runs the check against it,
# once per scenario of the acceptance criteria plus the edge cases (removed feature, zero base ref, ...).
#
# Usage: ci/check-version-bump.test.sh
# Needs git, jq and sort -V. Exits non-zero if any scenario behaves differently than expected.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHECK_SCRIPT="${REPO_ROOT}/ci/check-version-bump.sh"

work_dir="$(mktemp -d)"
trap 'rm -rf "${work_dir}"' EXIT

# The commits only exist inside the throwaway repo.
export GIT_AUTHOR_NAME="test" GIT_AUTHOR_EMAIL="test@example.invalid"
export GIT_COMMITTER_NAME="test" GIT_COMMITTER_EMAIL="test@example.invalid"

failures=0

# write_feature <feature> <version>: create or overwrite the feature's metadata file.
write_feature() {
    mkdir -p "src/$1"
    printf '{"id": "%s", "version": "%s"}\n' "$1" "$2" > "src/$1/devcontainer-feature.json"
}

# expect <pass|fail> <description> [output-pattern ...]: run the check against ${check_ref} and
# compare the verdict; on "fail" the combined output must also match every pattern (fixed strings).
expect() {
    local verdict="$1" description="$2" output status=0 pattern
    shift 2
    output="$(ci/check-version-bump.sh "${check_ref}" 2>&1)" || status=$?
    if [ "${verdict}" = pass ] && [ "${status}" -ne 0 ]; then
        echo "FAIL: ${description} (expected pass, got exit ${status}): ${output}"
        failures=$((failures + 1))
        return
    elif [ "${verdict}" = fail ] && [ "${status}" -eq 0 ]; then
        echo "FAIL: ${description} (expected a failure, got exit 0)"
        failures=$((failures + 1))
        return
    fi
    for pattern in "$@"; do
        if ! grep -qF -- "${pattern}" <<<"${output}"; then
            echo "FAIL: ${description} (output lacks '${pattern}'): ${output}"
            failures=$((failures + 1))
            return
        fi
    done
    echo "ok: ${description}"
}

# commit_change: commit whatever the scenario modified on top of the base commit.
commit_change() {
    git add -A
    git commit -q -m change
}

cd "${work_dir}"
git init -q
mkdir ci
cp "${CHECK_SCRIPT}" ci/check-version-bump.sh
write_feature claude-code 1.0.1
write_feature opencode 1.0.0
for feature in claude-code opencode; do
    echo "echo install" > "src/${feature}/install.sh"
    echo "generated" > "src/${feature}/README.md"
    echo "notes" > "src/${feature}/NOTES.md"
done
git add -A
git commit -q -m base
base_sha="$(git rev-parse HEAD)"

# start_scenario: back to the base commit with a clean tree, which the check compares against.
start_scenario() {
    git reset -q --hard "${base_sha}"
    git clean -fdq
    check_ref="${base_sha}"
}

start_scenario
expect pass "no change under src/ passes"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
commit_change
expect fail "feature change without a version bump is rejected" "claude-code" "1.0.1"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
write_feature claude-code 1.0.2
commit_change
expect pass "feature change with a version bump passes"

start_scenario
echo "echo changed" >> src/claude-code/README.md
commit_change
expect pass "README.md change needs no bump"

start_scenario
echo "changed" >> src/claude-code/NOTES.md
commit_change
expect pass "NOTES.md change needs no bump"

start_scenario
mkdir src/claude-code/sub
echo "nested" > src/claude-code/sub/README.md
commit_change
expect fail "a README.md in a subdirectory is not exempt" "claude-code"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
write_feature claude-code 1.0.0
commit_change
expect fail "version decrease is rejected" "claude-code" "1.0.1" "1.0.0"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
write_feature claude-code 1.0.2-rc1
commit_change
expect fail "non-semver version is rejected" "claude-code" "1.0.2-rc1"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
printf '{"id": "claude-code"}\n' > src/claude-code/devcontainer-feature.json
commit_change
expect fail "missing version is rejected" "claude-code"

start_scenario
write_feature claude-code 1.9.0
git add -A
git commit -q -m "set 1.9.0"
check_ref="$(git rev-parse HEAD)"
echo "echo changed" >> src/claude-code/install.sh
write_feature claude-code 1.10.0
commit_change
expect pass "1.10.0 is higher than 1.9.0"

start_scenario
write_feature new-feature 1.0.0
echo "echo install" > src/new-feature/install.sh
commit_change
expect pass "new feature passes"

start_scenario
git rm -rq src/opencode
commit_change
expect pass "removed feature passes"

start_scenario
echo "echo changed" >> src/claude-code/install.sh
write_feature opencode 1.0.1
commit_change
expect fail "one bumped feature does not cover another changed feature" "claude-code"

# git C-quotes names with non-ASCII bytes, quotes or backslashes unless the diff is NUL-delimited.
start_scenario
printf 'echo changed\n' > "src/claude-code/scripts \303\274.sh"
commit_change
expect fail "a change to a file with a non-ASCII name needs a bump" "claude-code" "1.0.1"

start_scenario
printf 'echo changed\n' > 'src/claude-code/quote".sh'
commit_change
expect fail "a change to a file with a quote in its name needs a bump" "claude-code" "1.0.1"

start_scenario
check_ref="0000000000000000000000000000000000000000"
expect pass "all-zero base ref passes with a notice" "notice"

start_scenario
check_ref="not-a-ref"
expect fail "unknown base ref is rejected" "not-a-ref"

if [ "${failures}" -gt 0 ]; then
    echo "ci/check-version-bump.test.sh: ${failures} scenario(s) failed" >&2
    exit 1
fi
echo "all scenarios passed"
