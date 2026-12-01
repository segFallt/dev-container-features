#!/bin/bash
set -e

# Import test library (provided by the devcontainer CLI)
# shellcheck source=/dev/null
source dev-container-features-test-lib

check "claude is on PATH" bash -c "command -v claude"
check "claude --version works" bash -c "claude --version"
check "permissions file exists" bash -c "test -f $HOME/.claude/settings.local.json"
check "docker is installed" bash -c "command -v docker"
# docker-in-docker starts dockerd in the background when the container starts, so allow it up to 60 s.
if ! check "docker daemon is running" bash -c 'for _ in $(seq 60); do docker info >/dev/null 2>&1 && exit 0; sleep 1; done; docker info'; then
    # The CI log does not include the container's own dockerd log, so show the likely causes here.
    echo "kernel: $(uname -r)"
    update-alternatives --query iptables 2>/dev/null | grep '^Value:' || echo "iptables alternative: unknown"
    tail -n 40 /tmp/dockerd.log 2>/dev/null || echo "/tmp/dockerd.log not readable"
    # docker-in-docker v4 starts containerd first, so a containerd failure may not show in the dockerd log.
    tail -n 20 /tmp/containerd.log 2>/dev/null || true
fi

reportResults
