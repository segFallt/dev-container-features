#!/usr/bin/env bash
# Self-test for ci/changed-features.sh and for the --changed-since option of ci/test.sh. It builds a throwaway
# git repo and runs both against it, once per scenario of the acceptance criteria plus the edge cases (removed
# or new feature, odd file names, zero or unknown base ref, ...). The test runner is covered with a stub
# devcontainer CLI that only records its arguments, so no Docker and no npm install are needed.
#
# Usage: ci/changed-features.test.sh
# Needs git, bash, and npx (from Node.js) for the ci/test.sh cases. Exits non-zero if any scenario fails.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ci/test.sh starts the stub through `npx --no-install`, so a missing npx must not turn into silent passes.
command -v npx >/dev/null || { echo "ci/changed-features.test.sh: npx not found, it is needed for the ci/test.sh cases" >&2; exit 1; }

work_dir="$(mktemp -d)"
trap 'rm -rf "${work_dir}"' EXIT

# The commits only exist inside the throwaway repo.
export GIT_AUTHOR_NAME="test" GIT_AUTHOR_EMAIL="test@example.invalid"
export GIT_COMMITTER_NAME="test" GIT_COMMITTER_EMAIL="test@example.invalid"

features=(claude-code documentation-as-code opencode)
shared_inputs=(ci/test.sh ci/changed-features.sh package.json package-lock.json .gitlab-ci.yml .gitattributes)
failures=0

# fail_check <description> [detail]: count and report one failed check.
fail_check() {
    echo "FAIL: $1${2:+ ($2)}"
    failures=$((failures + 1))
}

# expect_features <description> [id ...]: ci/changed-features.sh against ${check_ref} must succeed and print
# exactly these ids on stdout, one per line, in this order (none: nothing printed).
expect_features() {
    local description="$1" expected actual status=0
    shift
    expected="$(printf '%s\n' "$@")"
    actual="$(ci/changed-features.sh "${check_ref}" 2>/dev/null)" || status=$?
    if [ "${status}" -ne 0 ]; then
        fail_check "${description}" "expected success, got exit ${status}"
    elif [ "${actual}" != "${expected}" ]; then
        fail_check "${description}" "expected '${expected//$'\n'/ }', got '${actual//$'\n'/ }'"
    else
        echo "ok: ${description}"
    fi
}

# expect_failure <description> <pattern> [arg ...]: ci/changed-features.sh with these arguments must fail,
# print nothing on stdout, and its stderr must contain the pattern (a fixed string).
expect_failure() {
    local description="$1" pattern="$2" stdout status=0
    shift 2
    stdout="$(ci/changed-features.sh "$@" 2>"${work_dir}/err")" || status=$?
    if [ "${status}" -eq 0 ]; then
        fail_check "${description}" "expected a failure, got exit 0"
    elif [ -n "${stdout}" ]; then
        fail_check "${description}" "stdout is not empty: ${stdout}"
    elif ! grep -qF -- "${pattern}" "${work_dir}/err"; then
        fail_check "${description}" "stderr lacks '${pattern}': $(cat "${work_dir}/err")"
    else
        echo "ok: ${description}"
    fi
}

# commit_change: commit whatever the scenario modified on top of the base commit.
commit_change() {
    git add -A
    git commit -q -m change
}

# write_file <path> [content]: create the file (and its directory) with one line of content.
write_file() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "${2:-content}" > "$1"
}

cd "${work_dir}"
git init -q
mkdir ci
cp "${REPO_ROOT}/ci/changed-features.sh" "${REPO_ROOT}/ci/test.sh" ci/
echo "# stand-in" > ci/lint.sh
echo "# stand-in" > ci/other.sh
for feature in "${features[@]}"; do
    write_file "src/${feature}/devcontainer-feature.json" "{\"id\": \"${feature}\", \"version\": \"1.0.0\"}"
    write_file "src/${feature}/install.sh" "echo install"
    write_file "src/${feature}/README.md" "generated"
    write_file "src/${feature}/NOTES.md" "notes"
    write_file "test/${feature}/test.sh" "echo test"
done
for file in package.json package-lock.json .gitlab-ci.yml .gitattributes README.md; do
    write_file "${file}"
done
write_file .gitignore "node_modules/"
git add -A
git commit -q -m base
base_sha="$(git rev-parse HEAD)"

# start_scenario: back to the base commit with a clean tree, which the check compares against.
start_scenario() {
    git reset -q --hard "${base_sha}"
    git clean -fdq
    check_ref="${base_sha}"
}

echo "# ci/changed-features.sh"
start_scenario
expect_features "no changes selects nothing"

start_scenario
echo "echo changed" >> src/opencode/install.sh
commit_change
expect_features "a change under src/opencode selects only opencode" opencode

start_scenario
echo "echo changed" >> test/claude-code/test.sh
commit_change
expect_features "a change only under test/claude-code selects only claude-code" claude-code

start_scenario
echo "echo changed" >> src/opencode/install.sh
echo "echo changed" >> test/claude-code/test.sh
commit_change
expect_features "two changed features are both selected, sorted" claude-code opencode

start_scenario
echo "echo changed" >> src/opencode/install.sh
echo "echo changed" >> test/opencode/test.sh
write_file src/opencode/more.sh
commit_change
expect_features "several changed files in one feature select it once" opencode

start_scenario
echo "changed" >> src/documentation-as-code/README.md
commit_change
expect_features "a change only to the feature README.md selects nothing"

start_scenario
echo "changed" >> src/documentation-as-code/NOTES.md
commit_change
expect_features "a change only to the feature NOTES.md selects nothing"

start_scenario
write_file src/documentation-as-code/sub/README.md
commit_change
expect_features "a README.md in a subdirectory is not exempt" documentation-as-code

start_scenario
echo "changed" >> src/opencode/README.md
echo "echo changed" >> src/claude-code/install.sh
commit_change
expect_features "an exempt file does not hide another feature's change" claude-code

for shared in "${shared_inputs[@]}"; do
    start_scenario
    echo "# changed" >> "${shared}"
    commit_change
    expect_features "a change to ${shared} selects every feature" "${features[@]}"
done

for unrelated in README.md ci/lint.sh ci/other.sh; do
    start_scenario
    echo "# changed" >> "${unrelated}"
    commit_change
    expect_features "a change to ${unrelated} selects nothing"
done

start_scenario
git rm -rq src/opencode
commit_change
expect_features "a removed feature is not selected and pulls in no other feature"

start_scenario
git rm -rq src/opencode
commit_change
check_ref="$(git rev-parse HEAD)"
echo "echo changed" >> test/opencode/test.sh
commit_change
expect_features "a change only to the test/ dir of a removed feature selects nothing"

# With rename detection git lists only the new path, so the feature a file moved out of would go untested.
# The unique content makes git detect the move as a rename; ci/changed-features.sh must pass --no-renames.
for dir in src test; do
    start_scenario
    seq 1 50 > "${dir}/opencode/moved.sh"
    commit_change
    check_ref="$(git rev-parse HEAD)"
    git mv "${dir}/opencode/moved.sh" "${dir}/claude-code/moved.sh"
    commit_change
    expect_features "a file moved between features under ${dir}/ selects both features" claude-code opencode
done

start_scenario
write_file src/new-feature/devcontainer-feature.json '{"id": "new-feature", "version": "1.0.0"}'
write_file src/new-feature/install.sh "echo install"
commit_change
expect_features "a new feature is discovered without a script change" new-feature

start_scenario
write_file src/not-a-feature/install.sh "echo install"
commit_change
expect_features "a src/ dir without devcontainer-feature.json is not a feature"

# git C-quotes names with non-ASCII bytes, quotes or backslashes unless the diff is NUL-delimited.
start_scenario
write_file $'src/claude-code/sp ace \xc3\xbc.sh'
commit_change
expect_features "a file name with a space and a non-ASCII byte under src/ selects its feature" claude-code

start_scenario
write_file 'src/opencode/quote".sh'
commit_change
expect_features "a file name with a quote under src/ selects its feature" opencode

start_scenario
write_file $'test/documentation-as-code/sp ace \xc3\xbc "q".sh'
commit_change
expect_features "an odd file name under test/ selects its feature" documentation-as-code

start_scenario
if write_file $'src/claude-code/new\nline.sh' 2>/dev/null; then
    commit_change
    expect_features "a file name with a newline selects its feature" claude-code
else
    echo "skip: this file system does not allow a newline in a file name"
fi

start_scenario
check_ref="0000000000000000000000000000000000000000"
expect_features "an all-zero base ref selects every feature" "${features[@]}"

start_scenario
expect_failure "an unknown base ref fails and names the ref" "not-a-ref" not-a-ref
expect_failure "an unknown base ref hints at the full history" "full history" not-a-ref
expect_failure "no argument fails with the usage" "usage: ci/changed-features.sh <base-ref>"
expect_failure "two arguments fail with the usage" "usage: ci/changed-features.sh <base-ref>" one two

start_scenario
echo "echo changed" >> src/opencode/install.sh
commit_change
if [ "$(ci/changed-features.sh "${check_ref}" 2>&1 >/dev/null)" = "ci/changed-features.sh: compared ${check_ref}..HEAD, features to test: opencode" ]; then
    echo "ok: the decision is logged as one line on stderr"
else
    fail_check "the decision is logged as one line on stderr" "$(ci/changed-features.sh "${check_ref}" 2>&1 >/dev/null)"
fi

echo "# ci/test.sh against a stub devcontainer CLI"
# The stub appends one line per call (its arguments) to ${stub_log} and succeeds.
stub_log="${work_dir}/stub.log"
mkdir -p node_modules/.bin
cat > node_modules/.bin/devcontainer <<STUB
#!/usr/bin/env bash
echo "\$*" >> "${stub_log}"
STUB
chmod +x node_modules/.bin/devcontainer

# run_test_script [arg ...]: run ci/test.sh, leaving its exit code and output in ${test_status},
# ${work_dir}/out and ${work_dir}/err, and the stub's calls in ${stub_log}.
run_test_script() {
    : > "${stub_log}"
    test_status=0
    ci/test.sh "$@" > "${work_dir}/out" 2> "${work_dir}/err" || test_status=$?
}

# check_test_script <description> <exit-code> <stub-calls> [stdout-pattern]: compare the last run with the
# expected exit code and stub calls (the whole log, one line per call) and, if given, a pattern in stdout.
check_test_script() {
    local description="$1" expected_status="$2" expected_calls="$3" pattern="${4:-}" calls
    calls="$(cat "${stub_log}")"
    if { [ "${expected_status}" = 0 ] && [ "${test_status}" -ne 0 ]; } || { [ "${expected_status}" != 0 ] && [ "${test_status}" -eq 0 ]; }; then
        fail_check "${description}" "expected exit ${expected_status}, got ${test_status}: $(cat "${work_dir}/out" "${work_dir}/err")"
    elif [ "${calls}" != "${expected_calls}" ]; then
        fail_check "${description}" "expected stub calls '${expected_calls}', got '${calls}'"
    elif [ -n "${pattern}" ] && ! grep -qF -- "${pattern}" "${work_dir}/out"; then
        fail_check "${description}" "stdout lacks '${pattern}': $(cat "${work_dir}/out")"
    else
        echo "ok: ${description}"
    fi
}

# check_usage_error <description>: the last run failed with the one-line usage message on stderr.
check_usage_error() {
    if grep -qF "ci/test.sh: usage: " "${work_dir}/err"; then
        check_test_script "$1" nonzero ""
    else
        fail_check "$1" "stderr lacks the usage message: $(cat "${work_dir}/err")"
    fi
}

cli="features test --project-folder . --base-image ubuntu:24.04"

start_scenario
run_test_script
check_test_script "no argument tests every feature (no --features)" 0 "${cli}"
run_test_script claude-code
check_test_script "a feature name is passed on as before" 0 "${cli} --features claude-code"
run_test_script claude-code opencode
check_test_script "several feature names are passed on as before" 0 "${cli} --features claude-code opencode"

echo "# a change to the README only"
echo "changed" >> README.md
commit_change
run_test_script --changed-since "${check_ref}"
check_test_script "no feature changes skips the tests and never calls the CLI" 0 "" "no feature changes since ${check_ref}"

# The skip path must not need Docker or the devcontainer CLI, so run it without node_modules.
mv node_modules node_modules.off
run_test_script --changed-since "${check_ref}"
mv node_modules.off node_modules
check_test_script "the skip path needs no devcontainer CLI" 0 "" "no feature changes since"

echo "# a change to one feature"
start_scenario
echo "echo changed" >> src/opencode/install.sh
commit_change
run_test_script --changed-since "${check_ref}"
check_test_script "one changed feature is the only one tested" 0 "${cli} --features opencode"

start_scenario
echo "echo changed" >> src/opencode/install.sh
echo "echo changed" >> test/claude-code/test.sh
commit_change
run_test_script --changed-since "${check_ref}"
check_test_script "two changed features are both tested" 0 "${cli} --features claude-code opencode"

start_scenario
echo "# changed" >> .gitlab-ci.yml
commit_change
run_test_script --changed-since "${check_ref}"
check_test_script "a shared input tests every feature by name" 0 "${cli} --features claude-code documentation-as-code opencode"

echo "# usage errors and an unknown base ref"
start_scenario
run_test_script --changed-since
check_usage_error "--changed-since without a value is a usage error"
run_test_script --changed-since one two
check_usage_error "--changed-since with two values is a usage error"
run_test_script --changed-since "${check_ref}" claude-code
check_usage_error "--changed-since with a feature name is a usage error"
run_test_script claude-code --changed-since "${check_ref}"
check_usage_error "a feature name before --changed-since is a usage error"

run_test_script --changed-since not-a-ref
if grep -qF "not-a-ref" "${work_dir}/err"; then
    check_test_script "an unknown base ref fails the job and never calls the CLI" nonzero ""
else
    fail_check "an unknown base ref fails the job and never calls the CLI" "stderr does not name the ref: $(cat "${work_dir}/err")"
fi

if [ "${failures}" -gt 0 ]; then
    echo "ci/changed-features.test.sh: ${failures} scenario(s) failed" >&2
    exit 1
fi
echo "all scenarios passed"
