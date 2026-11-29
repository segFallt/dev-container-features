#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Default options only: claude must work in a non-login shell without extra features
check "claude is on PATH" bash -c "command -v claude"
check "claude --version works" bash -c "claude --version"
check "permissions file exists" bash -c "test -f $HOME/.claude/settings.local.json"

reportResults
