#!/usr/bin/env bash
# Publish every feature under src/ to an OCI registry. The CLI skips versions that already exist
# ("already exists, skipping"), so running this twice is safe.
#
# Usage: ci/publish.sh <registry> <namespace>
#   e.g. ci/publish.sh ghcr.io segfallt/dev-container-features
# Registry credentials come from the environment, never from an argument: the devcontainer CLI reads
# GITHUB_TOKEN for ghcr.io (the CI adapter sets it) and uses an existing `docker login` for other registries.
# Needs the pinned devcontainer CLI (`npm ci`). Run ci/validate.sh first; this script does not.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

fail() {
    echo "ci/publish.sh: $*" >&2
    exit 1
}

[ "$#" -eq 2 ] || fail "usage: ci/publish.sh <registry> <namespace>"
registry="$1"
namespace="$2"

[ -x node_modules/.bin/devcontainer ] || fail "devcontainer CLI not installed, run 'npm ci' first"

npx --no-install devcontainer features publish -r "${registry}" -n "${namespace}" ./src \
    || fail "publishing to ${registry}/${namespace} failed"
