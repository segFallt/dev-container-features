#!/usr/bin/env bash
# Self-test for ci/tag-release.sh. It copies the script into a scratch repo with fixture features and
# runs it against a stub standing in for curl (via the CURL override), so it is offline and uses no real token.
#
# Usage: ci/tag-release.test.sh        Needs bash and jq. Exits non-zero if any check fails.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

FAKE_TOKEN="test-token-0123456789"
SHA="1111111111111111111111111111111111111111"
API_URL="https://gitlab.test/api/v4"

# Scratch repo: the script resolves its repo root from its own location, so it sees only the fixtures.
mkdir -p "${WORK_DIR}/repo/ci"
cp "${REPO_ROOT}/ci/tag-release.sh" "${WORK_DIR}/repo/ci/"
for feature in alpha:1.0.0 beta:2.1.0; do
    mkdir -p "${WORK_DIR}/repo/src/${feature%%:*}"
    printf '{"id": "%s", "version": "%s"}\n' "${feature%%:*}" "${feature##*:}" \
        > "${WORK_DIR}/repo/src/${feature%%:*}/devcontainer-feature.json"
done

# Stub for curl. Behavior comes from the environment:
#   STUB_EXISTING  space-separated tags the API reports as existing
#   STUB_GET_STATUS / STUB_POST_STATUS  force that status for every GET / POST
# It answers 401 unless the PRIVATE-TOKEN header carries FAKE_TOKEN, and logs one line per call
# (method, URL, form data) to STUB_LOG.
cat > "${WORK_DIR}/curl-stub" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
out="" url="" header="" data=""
while [ "$#" -gt 0 ]; do
    case "$1" in
        --output) out="$2"; shift ;;
        --header) header="$2"; shift ;;
        --data-urlencode) data+="$2 "; shift ;;
        --write-out) shift ;;
        http*) url="$1" ;;
    esac
    shift
done
method=GET
[ -z "${data}" ] || method=POST
echo "${method} ${url} ${data}" >> "${STUB_LOG}"
status=200
if [ "${header}" != "PRIVATE-TOKEN: ${FAKE_TOKEN}" ]; then
    status=401
elif [ "${method}" = POST ]; then
    status="${STUB_POST_STATUS:-201}"
else
    status="${STUB_GET_STATUS:-404}"
    for existing in ${STUB_EXISTING:-}; do
        [ "${url##*/}" != "${existing}" ] || status="${STUB_GET_STATUS:-200}"
    done
fi
echo '{"message":"stub"}' > "${out}"
printf '%s' "${status}"
[ "${status}" -lt 400 ] || exit 22
STUB
chmod +x "${WORK_DIR}/curl-stub"

failures=0
check() { # check <description> <command...>
    local description="$1"
    shift
    if "$@"; then
        echo "ok   ${description}"
    else
        echo "FAIL ${description}" >&2
        failures=$((failures + 1))
    fi
}

# run_script [VAR=value ...]: runs the script with the stub, leaving exit code, output and stub log in
# ${exit_code}, ${WORK_DIR}/output and ${WORK_DIR}/log.
run_script() {
    : > "${WORK_DIR}/log"
    exit_code=0
    env CURL="${WORK_DIR}/curl-stub" FAKE_TOKEN="${FAKE_TOKEN}" STUB_LOG="${WORK_DIR}/log" "$@" \
        "${WORK_DIR}/repo/ci/tag-release.sh" "${API_URL}" 42 "${SHA}" > "${WORK_DIR}/output" 2>&1 || exit_code=$?
}
with_token() { run_script RELEASE_TAG_TOKEN="${FAKE_TOKEN}" "$@"; }

exited_ok() { [ "${exit_code}" -eq 0 ]; }
exited_nonzero() { [ "${exit_code}" -ne 0 ]; }
output_has() { grep -qF -- "$1" "${WORK_DIR}/output"; }
output_lacks_token() { ! grep -qF -- "${FAKE_TOKEN}" "${WORK_DIR}/output" "${WORK_DIR}/log"; }
posts() { grep -c '^POST ' "${WORK_DIR}/log" || true; }
posted() { grep -qF "POST ${API_URL}/projects/42/repository/tags tag_name=$1 ref=${SHA}" "${WORK_DIR}/log"; }
posts_are() { [ "$(posts)" = "$1" ]; }

echo "# a new version is tagged at the given sha"
with_token
check "exits 0" exited_ok
check "creates feature_alpha_1.0.0 on the sha" posted feature_alpha_1.0.0
check "creates feature_beta_2.1.0 on the sha" posted feature_beta_2.1.0
check "creates exactly two tags" posts_are 2
check "token never appears in output or request URLs" output_lacks_token

echo "# an existing tag is skipped and not moved"
with_token STUB_EXISTING="feature_alpha_1.0.0 feature_beta_2.1.0"
check "exits 0" exited_ok
check "creates no tag" posts_are 0
check "reports the skip" output_has "feature_alpha_1.0.0: exists, skipped"

echo "# one feature tagged, one not"
with_token STUB_EXISTING="feature_alpha_1.0.0"
check "exits 0" exited_ok
check "creates only feature_beta_2.1.0" posted feature_beta_2.1.0
check "creates exactly one tag" posts_are 1

echo "# a missing token fails naming RELEASE_TAG_TOKEN"
run_script
check "exits non-zero" exited_nonzero
check "names RELEASE_TAG_TOKEN" output_has "RELEASE_TAG_TOKEN"
check "calls no API" posts_are 0
check "makes no request" test ! -s "${WORK_DIR}/log"

echo "# an unexpected API error on lookup fails with the status"
with_token STUB_GET_STATUS=500
check "exits non-zero" exited_nonzero
check "prints the HTTP status" output_has "HTTP status 500"
check "creates no tag" posts_are 0
check "token never appears in output or request URLs" output_lacks_token

echo "# an API error on creation fails with the status"
with_token STUB_POST_STATUS=403
check "exits non-zero" exited_nonzero
check "prints the HTTP status" output_has "HTTP status 403"
check "token never appears in output or request URLs" output_lacks_token

echo "# a rejected token fails"
run_script RELEASE_TAG_TOKEN=wrong-token
check "exits non-zero" exited_nonzero
check "prints the HTTP status" output_has "HTTP status 401"

[ "${failures}" -eq 0 ] || { echo "ci/tag-release.test.sh: ${failures} check(s) failed" >&2; exit 1; }
echo "ci/tag-release.test.sh: all checks passed"
