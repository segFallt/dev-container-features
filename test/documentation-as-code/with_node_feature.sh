#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Scenario with_node_feature: Node.js comes from the devcontainers node feature (nodeVersion=none),
# so npm's global prefix is owned by the remote user.
check "java 17 is installed" bash -c "java -version 2>&1 | grep -q 'version \"17\.'"
check "graphviz dot is on PATH" bash -c "command -v dot"
check "plantuml.jar exists" bash -c "test -f /plantuml/plantuml.jar"
check "plantuml runs" bash -c "java -jar /plantuml/plantuml.jar -version"
check "node is on PATH" bash -c "command -v node"
check "npm is on PATH" bash -c "command -v npm"
check "mmdc is on PATH" bash -c "command -v mmdc"
check "mmdc --version works" bash -c "mmdc --version"
check "puppeteer config exists" bash -c "test -f /plantuml/puppeteer-config.json"
check "puppeteer config has no-sandbox" bash -c "grep -q 'no-sandbox' /plantuml/puppeteer-config.json"
# The checks below only mean something for a non-root user (the node feature prefix is user-owned).
check "test runs as a non-root user" bash -c 'test "$(id -u)" -ne 0'
check "puppeteer cache dir is writable by the remote user" bash -c 'test -n "${PUPPETEER_CACHE_DIR}" && test -w "${PUPPETEER_CACHE_DIR}"'
# The cache is shared through the puppeteer group, so it survives the CLI changing the remote user's uid.
check "remote user is in the puppeteer group" bash -c 'id -nG | tr " " "\n" | grep -qx puppeteer'
check "puppeteer cache belongs to the puppeteer group, recursively" bash -c 'test -d "${PUPPETEER_CACHE_DIR:?}" && test -z "$(find "${PUPPETEER_CACHE_DIR}" ! -group puppeteer -print -quit)"'
check "puppeteer cache dirs are group-writable and setgid" bash -c 'test -z "$(find "${PUPPETEER_CACHE_DIR:?}" -type d ! -perm -2070 -print -quit)"'
# Mode, not access: files owned by the remote user would pass an access check even without group write.
check "puppeteer cache entries are group-writable, recursively" bash -c 'test -z "$(find "${PUPPETEER_CACHE_DIR:?}" ! -type l ! -perm -g+w -print -quit)"'
# Symlinks always show mode 777, so leave them out.
check "puppeteer cache is not world-writable" bash -c 'test -z "$(find "${PUPPETEER_CACHE_DIR:?}" ! -type l -perm -o+w -print -quit)"'
# Real download as the remote user. 130.0.6723.116 differs from the build mermaid-cli 12.x (Puppeteer 25)
# and 11.x (Puppeteer 23.11.1, 131.0.6778.204) install, so the download is never a no-op.
check "remote user can download a browser into the shared cache" bash -c 'test -d "${PUPPETEER_CACHE_DIR:?}" && npx --yes @puppeteer/browsers@3.3.0 install chrome-headless-shell@130.0.6723.116 --path "${PUPPETEER_CACHE_DIR}"'
# `mmdc --version` never launches a browser, so render a diagram to prove the browser is where mmdc looks.
check "mmdc renders a flowchart to SVG" bash -c '
    dir="$(mktemp -d)" &&
    echo "graph TD; A-->B;" > "${dir}/in.mmd" &&
    mmdc -p /plantuml/puppeteer-config.json -i "${dir}/in.mmd" -o "${dir}/out.svg" &&
    test -s "${dir}/out.svg"'
reportResults
