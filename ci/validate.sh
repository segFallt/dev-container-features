#!/usr/bin/env bash
# Validate every src/<feature>/devcontainer-feature.json against the Dev Container Feature schema.
#
# Schema: ci/schemas/devContainerFeature.schema.json, vendored from
#   https://github.com/devcontainers/spec/blob/1b2baddb5f1071ca0e8bcb7eb56dbc9d3e4a674f/schemas/devContainerFeature.schema.json
# (commit 1b2baddb5f1071ca0e8bcb7eb56dbc9d3e4a674f; byte-identical to the copy bundled in devcontainers/action).
# --allow-union-types matches the Ajv settings devcontainers/action uses.
#
# Usage: ci/validate.sh        Needs the pinned ajv-cli (`npm ci`).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

if [ ! -x node_modules/.bin/ajv ]; then
    echo "ci/validate.sh: ajv-cli not installed, run 'npm ci' first" >&2
    exit 1
fi

# ajv-cli validates nothing and exits 0 when a glob matches no file, so check every feature dir ourselves.
shopt -s nullglob
feature_dirs=(src/*/)
[ "${#feature_dirs[@]}" -gt 0 ] || { echo "ci/validate.sh: no feature directories under src/" >&2; exit 1; }
for feature_dir in "${feature_dirs[@]}"; do
    [ -f "${feature_dir}devcontainer-feature.json" ] \
        || { echo "ci/validate.sh: missing ${feature_dir}devcontainer-feature.json" >&2; exit 1; }
done

if ! npx --no-install ajv validate --spec=draft7 --allow-union-types \
    -s ci/schemas/devContainerFeature.schema.json -d "src/*/devcontainer-feature.json"; then
    echo "ci/validate.sh: feature metadata does not match the schema" >&2
    exit 1
fi
