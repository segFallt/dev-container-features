#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Scenario with_debian13: Debian 13 (trixie) has no openjdk-17-jdk, so the feature installs the base's default JDK.
# Node.js comes from the devcontainers node feature, as in with_node_feature.
# The first number after `version "` is the major version; Java 8 and older print 1.x, which fails the check.
check "java major version is at least 17" bash -c 'test "$(java -version 2>&1 | sed -n "s/.*version \"\([0-9]*\).*/\1/p" | head -n1)" -ge 17'
check "graphviz dot is on PATH" bash -c "command -v dot"
check "plantuml.jar exists" bash -c "test -f /plantuml/plantuml.jar"
check "plantuml runs" bash -c "java -jar /plantuml/plantuml.jar -version"
check "puppeteer config exists" bash -c "test -f /plantuml/puppeteer-config.json"
check "puppeteer config has no-sandbox" bash -c "grep -q 'no-sandbox' /plantuml/puppeteer-config.json"
# PlantUML prints nothing on success, so any output is an error. A class diagram needs Graphviz (dot).
check "plantuml renders a class diagram to SVG with no error output" bash -c '
    dir="$(mktemp -d)" &&
    printf "@startuml\nclass A\nclass B\nA --> B\n@enduml\n" > "${dir}/in.puml" &&
    output="$(java -jar /plantuml/plantuml.jar -tsvg "${dir}/in.puml" 2>&1)" &&
    test -z "${output}" &&
    test -s "${dir}/in.svg"'
check "mmdc is on PATH" bash -c "command -v mmdc"
check "mmdc renders a flowchart to SVG" bash -c '
    dir="$(mktemp -d)" &&
    echo "graph TD; A-->B;" > "${dir}/in.mmd" &&
    mmdc -p /plantuml/puppeteer-config.json -i "${dir}/in.mmd" -o "${dir}/out.svg" &&
    test -s "${dir}/out.svg"'
reportResults
