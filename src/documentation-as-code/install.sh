#!/bin/bash
set -euo pipefail

# Prevent debconf prompts (e.g. tzdata on minimal Ubuntu images) from hanging the install
export DEBIAN_FRONTEND=noninteractive

# The devcontainer CLI sets _REMOTE_USER; default to root when the script runs outside it
_REMOTE_USER="${_REMOTE_USER:-root}"

# Feature options (injected by dev container CLI)
PLANTUMLVERSION="${PLANTUMLVERSION:-1.2025.7}"
MERMAIDVERSION="${MERMAIDVERSION:-latest}"
NODEVERSION="${NODEVERSION:-none}"

echo "Installing Documentation as Code feature..."
echo "  PlantUML version: ${PLANTUMLVERSION}"
echo "  Mermaid CLI version: ${MERMAIDVERSION}"
echo "  Node.js version: ${NODEVERSION}"

# ---------- Helper ----------
apt_get_update_if_needed() {
    if [ ! -d "/var/lib/apt/lists" ] || [ "$(ls /var/lib/apt/lists/ 2>/dev/null | wc -l)" = "0" ]; then
        apt-get update
    fi
}

# ---------- 1. System dependencies ----------
echo "Installing system dependencies (JDK 17 where available, otherwise the base's default JDK; Graphviz; Chromium/Puppeteer libs)..."
apt_get_update_if_needed

# JDK 17 where the base offers it (Ubuntu 24.04, Debian 12); otherwise the base's default JDK (Debian 13 has no JDK 17)
JDK_PKG="openjdk-17-jdk"
if ! apt-cache show openjdk-17-jdk &>/dev/null; then
    JDK_PKG="default-jdk"
fi

# Determine the correct appindicator package name (older vs newer Ubuntu/Debian)
APPINDICATOR_PKG="libappindicator3-1"
if ! apt-cache show libappindicator3-1 &>/dev/null; then
    APPINDICATOR_PKG="libayatana-appindicator3-1"
fi

# libasound2 is virtual on newer Ubuntu (24.04+), where it is replaced by libasound2t64
ASOUND_PKG="libasound2"
if apt-cache show libasound2t64 &>/dev/null; then
    ASOUND_PKG="libasound2t64"
fi

apt-get install -y --no-install-recommends \
    "${JDK_PKG}" \
    graphviz \
    curl \
    git \
    ca-certificates \
    fonts-liberation \
    "${APPINDICATOR_PKG}" \
    "${ASOUND_PKG}" \
    libatk-bridge2.0-0 \
    libatk1.0-0 \
    libc6 \
    libcairo2 \
    libcups2 \
    libdbus-1-3 \
    libexpat1 \
    libfontconfig1 \
    libgbm1 \
    libgcc1 \
    libglib2.0-0 \
    libgtk-3-0 \
    libnspr4 \
    libnss3 \
    libpango-1.0-0 \
    libpangocairo-1.0-0 \
    libstdc++6 \
    libx11-6 \
    libx11-xcb1 \
    libxcb1 \
    libxcomposite1 \
    libxcursor1 \
    libxdamage1 \
    libxext6 \
    libxfixes3 \
    libxi6 \
    libxrandr2 \
    libxrender1 \
    libxss1 \
    libxtst6 \
    lsb-release \
    unzip \
    wget \
    xdg-utils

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

# ---------- 3. Clean up APT cache ----------
rm -rf /var/lib/apt/lists/*

# ---------- 4. Download PlantUML JAR ----------
echo "Downloading PlantUML ${PLANTUMLVERSION}..."
mkdir -p /plantuml
curl -SLo /plantuml/plantuml.jar \
    "https://github.com/plantuml/plantuml/releases/download/v${PLANTUMLVERSION}/plantuml-gplv2-${PLANTUMLVERSION}.jar"
chmod +x /plantuml/plantuml.jar

# ---------- 5. Write Puppeteer config ----------
echo "Writing Puppeteer config..."
cat > /plantuml/puppeteer-config.json <<'EOF'
{
    "args": [
        "--no-sandbox",
        "--disable-setuid-sandbox",
        "--disable-dev-shm-usage",
        "--disable-gpu"
    ]
}
EOF

# ---------- 6. Set ownership ----------
chown -R "${_REMOTE_USER}:${_REMOTE_USER}" /plantuml

# ---------- 7. Install Mermaid CLI ----------
# Shared Puppeteer browser cache. containerEnv sets PUPPETEER_CACHE_DIR at runtime; export it here
# too so the install downloads the browser into the same place the remote user's mmdc will look.
export PUPPETEER_CACHE_DIR="${PUPPETEER_CACHE_DIR:-/usr/local/share/puppeteer}"
mkdir -p "${PUPPETEER_CACHE_DIR}"

if [ "${MERMAIDVERSION}" = "none" ]; then
    echo "Skipping Mermaid CLI install (mermaidVersion=none)."
elif ! command -v npm &>/dev/null; then
    echo "WARNING: npm not found. Skipping Mermaid CLI install. Set nodeVersion or use the node feature to provide Node.js."
else
    echo "Installing @mermaid-js/mermaid-cli..."
    if [ "${MERMAIDVERSION}" = "latest" ]; then
        MERMAID_PKG="@mermaid-js/mermaid-cli"
    else
        MERMAID_PKG="@mermaid-js/mermaid-cli@${MERMAIDVERSION}"
    fi
    # Install as the owner of npm's global prefix: root for NodeSource (root-owned /usr), the remote
    # user for the node feature (user-owned nvm dir). The cache must be writable by that user, because
    # Puppeteer's postinstall swallows download errors and would otherwise leave the cache empty.
    # NPM_OWNER need not be in the puppeteer group, so own the dir for the install; the group block below restores it.
    # `su` without `-` keeps PUPPETEER_CACHE_DIR but resets PATH, so pass PATH explicitly.
    # --allow-scripts is needed because npm >= 11.16 skips dependency install scripts in global installs.
    NPM_OWNER="$(stat -c %U "$(npm prefix -g)")"
    chown "${NPM_OWNER}:" "${PUPPETEER_CACHE_DIR}"
    su "${NPM_OWNER}" -c "PATH=$(printf '%q' "${PATH}") npm install -g --allow-scripts=puppeteer $(printf '%q' "${MERMAID_PKG}")"

    # Puppeteer deletes a browser archive once it has extracted it, so a leftover zip means the extraction failed
    # silently: extract-zip 2.0.1 (in @puppeteer/browsers 2.6.1, used by mermaid-cli 11.4.1) stops early on Node 26.
    # Extract those archives with unzip, which does not depend on Node.
    # shortcut: assumes the Puppeteer 22+ cache layout <browser>/<buildId>-<archive>.zip -> <browser>/linux-<buildId>/. Puppeteer 19 (mermaid-cli 10.x)
    # names its archive chrome-linux.zip and arm64 uses linux_arm-<buildId>; both end in the loud failure below, not a silent one.
    for archive in "${PUPPETEER_CACHE_DIR}"/*/*.zip; do
        [ -e "${archive}" ] || continue
        archive_name="$(basename "${archive}" .zip)"
        browser_dir="${archive%/*}/linux-${archive_name%%-*}"
        echo "Extracting ${archive} (Puppeteer's extraction did not finish)..."
        su "${NPM_OWNER}" -c "unzip -oq $(printf '%q' "${archive}") -d $(printf '%q' "${browser_dir}") && rm -f $(printf '%q' "${archive}")"
    done

    # Puppeteer swallows download and extraction errors, so fail here instead of when the first diagram renders.
    # Ask the Puppeteer that mermaid-cli resolves where it expects its browsers: from Puppeteer 22 on, mmdc launches
    # chrome-headless-shell (headless: 'shell') next to the full chrome. Puppeteer 19 (mermaid-cli 10.x) throws on an options
    # object, so the second path is asked for only on Puppeteer 22+. executablePath() is async since Puppeteer 24.
    MERMAID_CLI_PACKAGE_JSON="$(npm root -g)/@mermaid-js/mermaid-cli/package.json"
    if ! BROWSER_PATHS="$(node -e '
        const fs = require("fs");
        const resolve = require("module").createRequire(process.argv[1]);
        const puppeteer = resolve("puppeteer");
        const major = parseInt(resolve("puppeteer/package.json").version, 10);
        const calls = [puppeteer.executablePath()];
        if (major >= 22) calls.push(puppeteer.executablePath({ headless: "shell" }));
        Promise.all(calls).then((paths) => {
            const missing = [...new Set(paths)].filter((path) => !fs.existsSync(path));
            [...new Set(paths)].forEach((path) => console.log((missing.includes(path) ? "missing " : "found   ") + path));
            process.exit(missing.length ? 1 : 0);
        });' "${MERMAID_CLI_PACKAGE_JSON}")"; then
        echo "ERROR: a browser for Puppeteer is missing after installing Mermaid CLI (cache ${PUPPETEER_CACHE_DIR}); mmdc cannot render diagrams." >&2
        echo "${BROWSER_PATHS:-no path reported}" >&2
        exit 1
    fi
    echo "Browsers for Puppeteer:"
    echo "${BROWSER_PATHS}"
fi

# Share the cache through a group, not the remote user's uid: the dev container CLI can change that uid when the
# container is created (updateRemoteUserUID) and only re-owns the home folder. Same pattern as the node feature's
# nvm group.
PUPPETEER_GROUP="puppeteer"
getent group "${PUPPETEER_GROUP}" >/dev/null || groupadd -r "${PUPPETEER_GROUP}"
if [ "${_REMOTE_USER}" != "root" ]; then
    usermod -aG "${PUPPETEER_GROUP}" "$(id -un "${_REMOTE_USER}")"
fi
# chgrp -R changes symlinks themselves, not their targets
chgrp -R "${PUPPETEER_GROUP}" "${PUPPETEER_CACHE_DIR}"
chmod -R g+rwX "${PUPPETEER_CACHE_DIR}"
# setgid: files and dirs created later inherit the group (not group write; that follows the creator's umask)
find "${PUPPETEER_CACHE_DIR}" -type d -exec chmod g+s {} +

echo "Documentation as Code feature installation complete."
