#!/usr/bin/env bash
# Create the release tag feature_<id>_<version> on GitLab for every src/<feature>/devcontainer-feature.json
# whose tag does not exist yet. Existing tags are skipped, never moved: an unchanged feature keeps its
# tag on an older commit.
#
# Usage: ci/tag-release.sh <api-url> <project-id> <sha>
#   api-url     GitLab REST API root, e.g. https://gitlab.example.com/api/v4
#   project-id  numeric project ID or URL-encoded path
#   sha         commit the new tags point at
# Needs jq, curl and the token in the environment variable RELEASE_TAG_TOKEN (a project access token
# with the api scope; the Tags API rejects write_repository). The token is only sent in a request header.
# CURL overrides the curl command (used by ci/tag-release.test.sh to run against a stub).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

fail() {
    echo "ci/tag-release.sh: $*" >&2
    exit 1
}

[ "$#" -eq 3 ] || fail "usage: ci/tag-release.sh <api-url> <project-id> <sha>"
api_url="$1"
project_id="$2"
sha="$3"

[ -n "${RELEASE_TAG_TOKEN:-}" ] || fail "RELEASE_TAG_TOKEN is not set (project access token with api scope)"
curl_cmd="${CURL:-curl}"
command -v "${curl_cmd}" >/dev/null || fail "${curl_cmd} not found"
command -v jq >/dev/null || fail "jq not found"

shopt -s nullglob
metadata_files=(src/*/devcontainer-feature.json)
[ "${#metadata_files[@]}" -gt 0 ] || fail "no src/<feature>/devcontainer-feature.json found"

body_file="$(mktemp)"
trap 'rm -f "${body_file}"' EXIT

# Calls the API and sets `status` to the HTTP status (000 when there was no response) and the response
# body in ${body_file}. A 4xx/5xx makes curl exit 22 with --fail-with-body but it still writes the status,
# so the exit code is ignored and `status` decides. --silent keeps the expected 404 off the log.
api() {
    status="$("${curl_cmd}" --silent --fail-with-body \
        --header "PRIVATE-TOKEN: ${RELEASE_TAG_TOKEN}" \
        --output "${body_file}" --write-out '%{http_code}' "$@")" || true
    status="${status:-000}"
}

api_error() {
    fail "$1 failed with HTTP status ${status} (000 = no response): $(head -c 300 "${body_file}")"
}

for metadata_file in "${metadata_files[@]}"; do
    tag="$(jq -er '(.id | strings) as $id | (.version | strings) as $version | "feature_\($id)_\($version)"' "${metadata_file}")" \
        || fail "${metadata_file} needs a string id and a string version"
    encoded_tag="$(jq -nr --arg tag "${tag}" '$tag | @uri')"

    api "${api_url}/projects/${project_id}/repository/tags/${encoded_tag}"
    case "${status}" in
        200)
            echo "${tag}: exists, skipped"
            ;;
        404)
            api --data-urlencode "tag_name=${tag}" --data-urlencode "ref=${sha}" \
                "${api_url}/projects/${project_id}/repository/tags"
            [ "${status}" = 201 ] || api_error "creating ${tag}"
            echo "${tag}: created at ${sha}"
            ;;
        *)
            api_error "checking ${tag}"
            ;;
    esac
done
