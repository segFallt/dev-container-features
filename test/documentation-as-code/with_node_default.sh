#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Scenario with_node_default: Debian 13 with the devcontainers node feature at its defaults (Node 26 at the time of
# writing) and Mermaid CLI 11.4.1. Puppeteer's own browser extraction silently fails on Node 26, so the feature
# extracts the downloaded Chrome itself; this scenario proves mmdc can then render.
check "node is on PATH" bash -c "command -v node"
check "mmdc is on PATH" bash -c "command -v mmdc"
check "mmdc --version works" bash -c "mmdc --version"
check "chrome binary exists in the puppeteer cache" bash -c 'test -x "$(find "${PUPPETEER_CACHE_DIR:?}" -type f -name chrome -print -quit)"'
check "chrome-headless-shell, the binary mmdc runs, exists in the puppeteer cache" bash -c 'test -x "$(find "${PUPPETEER_CACHE_DIR:?}" -type f -name chrome-headless-shell -print -quit)"'
check "no unextracted browser archive is left in the puppeteer cache" bash -c 'test -z "$(find "${PUPPETEER_CACHE_DIR:?}" -name "*.zip" -print -quit)"'
check "plantuml runs" bash -c "java -jar /plantuml/plantuml.jar -version"
check "puppeteer config exists" bash -c "test -f /plantuml/puppeteer-config.json"
# `mmdc --version` never launches a browser, so render a diagram to prove the browser is where mmdc looks.
check "mmdc renders a flowchart to SVG" bash -c '
    dir="$(mktemp -d)" &&
    echo "graph TD; A-->B;" > "${dir}/in.mmd" &&
    mmdc -p /plantuml/puppeteer-config.json -i "${dir}/in.mmd" -o "${dir}/out.svg" &&
    test -s "${dir}/out.svg"'
reportResults
