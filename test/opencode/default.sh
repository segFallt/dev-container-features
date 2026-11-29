#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

# Scenario default: latest OpenCode V2, installed for the remote user.
check "opencode is on PATH" bash -c "command -v opencode"
check "opencode reports a 2.x version" bash -c "opencode --version | grep -E '^opencode v2\.'"
# `opencode upgrade` rewrites the binary in place, so the user must own it (no root needed)
# shellcheck disable=SC2016 # single quotes: expand inside the inner bash, not here
check "opencode binary is writable by the current user" bash -c 'test -w "$(readlink -f "$(command -v opencode)")"'

reportResults
