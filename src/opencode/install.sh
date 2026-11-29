#!/bin/bash
set -euo pipefail

# Provided by the dev container CLI; defaults keep standalone runs sane under set -u
_REMOTE_USER="${_REMOTE_USER:-root}"
_REMOTE_USER_HOME="${_REMOTE_USER_HOME:-/root}"

# Feature options (injected by dev container CLI)
VERSION="${VERSION:-latest}"

echo "Installing OpenCode feature..."
echo "  Version: ${VERSION}"

# ---------- Helper ----------
# shellcheck disable=SC2012 # same helper as claude-code; apt list names are plain ASCII
apt_get_update_if_needed() {
    if [ ! -d "/var/lib/apt/lists" ] || [ "$(ls /var/lib/apt/lists/ 2>/dev/null | wc -l)" = "0" ]; then
        apt-get update
    fi
}

# ---------- 1. Install curl, tar and ca-certificates (required by the OpenCode installer) ----------
missing_pkgs=()
command -v curl &>/dev/null || missing_pkgs+=(curl)
command -v tar &>/dev/null || missing_pkgs+=(tar)
dpkg -s ca-certificates &>/dev/null || missing_pkgs+=(ca-certificates)
if [ "${#missing_pkgs[@]}" -gt 0 ]; then
    if ! command -v apt-get &>/dev/null; then
        echo "ERROR: ${missing_pkgs[*]} missing and apt-get is not available; install them in the base image." >&2
        exit 1
    fi
    echo "Installing ${missing_pkgs[*]}..."
    apt_get_update_if_needed
    apt-get install -y --no-install-recommends "${missing_pkgs[@]}"
fi

# ---------- Clean up apt cache ----------
rm -rf /var/lib/apt/lists/*

# ---------- 2. Install OpenCode V2 CLI ----------
echo "Installing OpenCode CLI..."
# Download as root to a file (not a pipe) so a failed download stops the script
installer="$(mktemp)"
trap 'rm -f "${installer}"' EXIT
curl -fsSL https://opencode.ai/v2/install -o "${installer}"
chmod 0644 "${installer}" # mktemp creates 0600 root-owned; the remote user must read it

# The installer must run as the remote user since it installs to $HOME/.opencode.
# --no-modify-path: we link onto the system PATH below instead of editing rc files.
# The version is passed as a flag only when pinned. `su -` resets the environment, so
# this feature's VERSION (possibly "latest") never reaches the installer, which would
# otherwise try to download a release literally named "latest".
# An unknown version makes the installer exit 1, which fails the build under set -e.
VERSION_ARG=""
if [ "${VERSION}" != "latest" ]; then
    VERSION_ARG=" --version $(printf '%q' "${VERSION}")"
fi
su - "${_REMOTE_USER}" -c "bash ${installer} --no-modify-path${VERSION_ARG}"

# Link onto the system PATH so opencode also works in non-login shells (e.g. docker exec)
ln -sf "${_REMOTE_USER_HOME}/.opencode/bin/opencode" /usr/local/bin/opencode

# Verify as the remote user; this also creates the user's opencode state/config dirs with the right owner
if ! su - "${_REMOTE_USER}" -c "opencode --version"; then
    echo "ERROR: OpenCode CLI is not runnable for user ${_REMOTE_USER} after install." >&2
    exit 1
fi

echo "OpenCode feature installation complete."
