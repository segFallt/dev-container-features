#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Scenario pinned_version: version=2.4.1 (older than latest, so ignored pinning is detectable).
check "opencode is on PATH" bash -c "command -v opencode"
check "opencode is version 2.4.1" bash -c "opencode --version | grep -E '^opencode v2\.4\.1$'"

reportResults
