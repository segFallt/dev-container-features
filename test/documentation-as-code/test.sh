#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Default options (nodeVersion=none): Node.js and Mermaid CLI are not installed.
check "java 17 is installed" bash -c "java -version 2>&1 | grep -q 'version \"17\.'"
check "graphviz dot is on PATH" bash -c "command -v dot"
check "plantuml.jar exists" bash -c "test -f /plantuml/plantuml.jar"
check "plantuml runs" bash -c "java -jar /plantuml/plantuml.jar -version"
check "puppeteer config exists" bash -c "test -f /plantuml/puppeteer-config.json"
check "puppeteer config has no-sandbox" bash -c "grep -q 'no-sandbox' /plantuml/puppeteer-config.json"
reportResults
