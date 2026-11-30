#!/usr/bin/env bash
# Fail if a feature changed since <base-ref> without a higher version in its devcontainer-feature.json.
# Publishing only pushes versions that do not exist yet, so a change without a bump is never released.
#
# Usage: ci/check-version-bump.sh <base-ref>
# Any changed file under src/<feature>/ counts, except the feature's own README.md (generated) and
# NOTES.md (docs only). The new version must be plain x.y.z (sort -V misorders pre-release suffixes)
# and higher than at <base-ref>. A feature that is new or removed passes, and so does a base ref of
# all zeros (no previous commit). Whether the bump level fits the change is left to review.
# Needs git, jq and sort -V (GNU or BusyBox).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

fail() {
    echo "ci/check-version-bump.sh: $*" >&2
    exit 1
}

[ "$#" -eq 1 ] || fail "usage: ci/check-version-bump.sh <base-ref>"
base_ref="$1"

if [[ "${base_ref}" =~ ^0+$ ]]; then
    echo "ci/check-version-bump.sh: notice: base ref is all zeros (no previous commit), nothing to compare"
    exit 0
fi
git rev-parse --verify --quiet "${base_ref}^{commit}" >/dev/null \
    || fail "base ref '${base_ref}' not found (is the clone shallow? CI needs full history)"

# Prints the version of a feature at a git ref (a missing file or key fails the script).
version_at() {
    local ref="$1" feature="$2" json
    json="$(git show "${ref}:src/${feature}/devcontainer-feature.json")" \
        || fail "cannot read src/${feature}/devcontainer-feature.json at ${ref}"
    jq -r '.version' <<<"${json}"
}

# Features with a changed file other than README.md/NOTES.md directly inside the feature directory.
# -z: without it git C-quotes names with non-ASCII bytes, quotes or backslashes, the feature name is
# then parsed wrongly and a change to such a file would pass unnoticed.
changed_features="$(
    git diff -z --name-only --no-renames "${base_ref}" HEAD -- src/ | while IFS= read -r -d '' path; do
        rest="${path#src/}"
        [[ "${rest}" == */* ]] || continue
        case "${rest#*/}" in README.md | NOTES.md) continue ;; esac
        echo "${rest%%/*}"
    done | sort -u
)"

# One line so a pipeline log shows what was compared, also when everything passes.
echo "ci/check-version-bump.sh: compared ${base_ref}..HEAD, features with changes: $(printf '%s' "${changed_features:-none}" | tr '\n' ' ')"

status=0
for feature in ${changed_features}; do
    # A feature that does not exist at one end is new or removed, so there is no bump to check.
    git cat-file -e "${base_ref}:src/${feature}" 2>/dev/null || continue
    git cat-file -e "HEAD:src/${feature}" 2>/dev/null || continue

    old_version="$(version_at "${base_ref}" "${feature}")"
    new_version="$(version_at HEAD "${feature}")"

    if ! [[ "${new_version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "ci/check-version-bump.sh: ${feature}: version '${new_version}' is not x.y.z (was ${old_version})" >&2
        status=1
    elif [ "${new_version}" = "${old_version}" ]; then
        echo "ci/check-version-bump.sh: ${feature}: changed but version is still ${old_version}" >&2
        status=1
    elif [ "$(printf '%s\n%s\n' "${old_version}" "${new_version}" | sort -V | tail -n 1)" != "${new_version}" ]; then
        echo "ci/check-version-bump.sh: ${feature}: version lowered from ${old_version} to ${new_version}" >&2
        status=1
    fi
done

exit "${status}"
