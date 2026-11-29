#!/bin/bash
set -euo pipefail

# Provided by the dev container CLI; defaults keep standalone runs sane under set -u
_REMOTE_USER="${_REMOTE_USER:-root}"
_REMOTE_USER_HOME="${_REMOTE_USER_HOME:-/root}"

# Feature options (injected by dev container CLI)
VERSION="${VERSION:-latest}"
INSTALLDEFAULTPERMISSIONS="${INSTALLDEFAULTPERMISSIONS:-true}"
INSTALLSYSTEMDEPS="${INSTALLSYSTEMDEPS:-false}"
NODEVERSION="${NODEVERSION:-none}"

echo "Installing Claude Code feature..."
echo "  Version: ${VERSION}"
echo "  Install default permissions: ${INSTALLDEFAULTPERMISSIONS}"
echo "  Install system deps: ${INSTALLSYSTEMDEPS}"
echo "  Node.js version: ${NODEVERSION}"

# ---------- Helper ----------
apt_get_update_if_needed() {
    if [ ! -d "/var/lib/apt/lists" ] || [ "$(ls /var/lib/apt/lists/ 2>/dev/null | wc -l)" = "0" ]; then
        apt-get update
    fi
}

# ---------- 1. Install curl and ca-certificates (required for HTTPS downloads) ----------
missing_pkgs=()
command -v curl &>/dev/null || missing_pkgs+=(curl)
dpkg -s ca-certificates &>/dev/null || missing_pkgs+=(ca-certificates)
if [ "${#missing_pkgs[@]}" -gt 0 ]; then
    echo "Installing ${missing_pkgs[*]}..."
    apt_get_update_if_needed
    apt-get install -y --no-install-recommends "${missing_pkgs[@]}"
fi

# ---------- 2. Install Node.js (if requested) ----------
if [ "${NODEVERSION}" != "none" ]; then
    echo "Installing Node.js ${NODEVERSION}..."
    apt_get_update_if_needed
    apt-get install -y --no-install-recommends ca-certificates gnupg2
    mkdir -p /etc/apt/keyrings
    curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
        | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg

    NODE_MAJOR="${NODEVERSION}"
    if [ "${NODEVERSION}" = "lts" ]; then
        NODE_MAJOR="22"
    fi

    echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
        > /etc/apt/sources.list.d/nodesource.list
    apt-get update
    apt-get install -y --no-install-recommends nodejs
fi

# ---------- 3. Install system dependencies (if requested) ----------
if [ "${INSTALLSYSTEMDEPS}" = "true" ]; then
    echo "Installing system dependencies..."
    apt_get_update_if_needed
    apt-get install -y --no-install-recommends \
        iptables \
        ipset \
        iproute2 \
        dnsutils
fi

# ---------- Clean up apt cache ----------
rm -rf /var/lib/apt/lists/*

# ---------- 4. Install Claude Code CLI ----------
echo "Installing Claude Code CLI..."
# Download as root to a file (not a pipe) so a failed download stops the script
installer="$(mktemp)"
trap 'rm -f "${installer}"' EXIT
curl -fsSL https://claude.ai/install.sh -o "${installer}"
chmod 0644 "${installer}" # mktemp creates 0600 root-owned; the remote user must read it

# The installer must run as the remote user since it installs to $HOME.
# It takes the version as a positional argument (stable|latest|X.Y.Z).
INSTALL_CMD="bash ${installer}"
if [ "${VERSION}" != "latest" ]; then
    INSTALL_CMD+=" $(printf '%q' "${VERSION}")"
fi
su - "${_REMOTE_USER}" -c "${INSTALL_CMD}"

# The installer only adds ~/.local/bin to PATH for some login shells; link onto the system PATH
ln -sf "${_REMOTE_USER_HOME}/.local/bin/claude" /usr/local/bin/claude
if ! su - "${_REMOTE_USER}" -c "claude --version"; then
    echo "ERROR: Claude Code CLI is not runnable for user ${_REMOTE_USER} after install." >&2
    exit 1
fi

# ---------- 5. Write default permissions file (if requested) ----------
if [ "${INSTALLDEFAULTPERMISSIONS}" = "true" ]; then
    echo "Writing default permissions to ${_REMOTE_USER_HOME}/.claude/settings.local.json..."
    CLAUDE_DIR="${_REMOTE_USER_HOME}/.claude"
    mkdir -p "${CLAUDE_DIR}"
    cat > "${CLAUDE_DIR}/settings.local.json" <<'PERMS'
{
  "permissions": {
    "allow": [
      "Bash(cat:*)",
      "Bash(docker run:*)",
      "Bash(docker exec:*)",
      "Bash(find:*)"
    ],
    "deny": [],
    "ask": []
  }
}
PERMS
    chown -R "${_REMOTE_USER}:${_REMOTE_USER}" "${CLAUDE_DIR}"
fi

echo "Claude Code feature installation complete."
