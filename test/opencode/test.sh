#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Default options only. Runs as root on whatever base image the CLI picks,
# so no assumptions about the remote user or Docker.
check "opencode is on PATH" bash -c "command -v opencode"
check "opencode --version works" bash -c "opencode --version"

reportResults
