# Dev Container Features

A collection of reusable [dev container features](https://containers.dev/implementors/features/) for common development workflows.

| Feature | Description |
|---------|-------------|
| [Claude Code](#claude-code) | Claude Code CLI for AI-assisted development |
| [Documentation as Code](#documentation-as-code) | PlantUML + Mermaid diagram-as-code environment |
| [OpenCode](#opencode) | OpenCode V2 CLI for AI-assisted development |

> **Base images:** all features install packages with `apt-get`, so they need a Debian-family base image (Debian or Ubuntu).

---

## Claude Code

Installs the [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI for AI-assisted development.

### Usage

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/claude-code:1": {}
    }
}
```

### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `version` | string | `latest` | Version of Claude Code to install (e.g., `latest` or a specific version) |
| `installDefaultPermissions` | boolean | `true` | Install default `.claude/settings.local.json` with common permissions (`cat`, `docker run`, `docker exec`, `find`) |
| `installSystemDeps` | boolean | `false` | Install networking/system tools (`iptables`, `ipset`, `iproute2`, `dnsutils`) |
| `nodeVersion` | string | `none` | Node.js version to install (e.g., `20`, `22`, `lts`). Set to `none` to skip. |

### Examples

#### Minimal

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/claude-code:1": {}
    }
}
```

This installs the latest Claude Code CLI and writes default permissions. Node.js must already be available in the base image or via another feature. To use `docker run`/`docker exec` permissions, add `ghcr.io/devcontainers/features/docker-in-docker:4` as a companion feature.

#### With Node.js

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/claude-code:1": {
            "nodeVersion": "22"
        }
    }
}
```

#### Pinned version, no default permissions

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/claude-code:1": {
            "version": "1.0.5",
            "installDefaultPermissions": false
        }
    }
}
```

#### With Docker-in-Docker

Add `docker-in-docker` as a companion feature to make `docker run`/`docker exec` permissions immediately usable:

```json
{
    "features": {
        "ghcr.io/devcontainers/features/docker-in-docker:4": {},
        "ghcr.io/segFallt/dev-container-features/claude-code:1": {}
    }
}
```

Use major version 4 or later. Version 2 selects legacy iptables when the image is built, so its Docker daemon fails to start on hosts whose kernel has no legacy iptables (xtables-legacy) support, for example Ubuntu 26.04 and GitHub's `ubuntu-latest` runners.

### What's Installed

- **Claude Code CLI** (`claude`) - the AI-assisted development tool
- **VS Code extension** - `anthropic.claude-code` is recommended via `customizations`
- **Default permissions** (optional) - `.claude/settings.local.json` with safe defaults for `cat`, `docker run`, `docker exec`, and `find`
- **System tools** (optional) - `iptables`, `ipset`, `iproute2`, `dnsutils`
- **Node.js** (optional) - required runtime for Claude Code if not already present

---

## Documentation as Code

Installs PlantUML, Mermaid CLI, and supporting tools for diagram-as-code documentation workflows.

### Usage

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/documentation-as-code:1": {}
    }
}
```

Node.js and npm must be available (either from the base image, the `node` feature, or by setting `nodeVersion`).

### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `plantumlVersion` | string | `1.2025.7` | PlantUML JAR version to install |
| `mermaidVersion` | string | `latest` | `@mermaid-js/mermaid-cli` version to install. Set to `none` to skip. |
| `nodeVersion` | string | `none` | Node.js version to install (e.g., `20`, `22`, `lts`). Set to `none` to skip. |

### Examples

#### With Node.js feature (recommended)

```json
{
    "features": {
        "ghcr.io/devcontainers/features/node:1": {
            "version": "22"
        },
        "ghcr.io/segFallt/dev-container-features/documentation-as-code:1": {}
    }
}
```

#### Self-contained (built-in Node.js)

```json
{
    "features": {
        "ghcr.io/segFallt/dev-container-features/documentation-as-code:1": {
            "nodeVersion": "22"
        }
    }
}
```

#### Pinned versions

```json
{
    "features": {
        "ghcr.io/devcontainers/features/node:1": {
            "version": "22"
        },
        "ghcr.io/segFallt/dev-container-features/documentation-as-code:1": {
            "plantumlVersion": "1.2025.7",
            "mermaidVersion": "11.4.1"
        }
    }
}
```

### What's Installed

- **JDK 17 where available, otherwise the base's default JDK** - runtime for PlantUML
- **Graphviz** - graph layout engine used by PlantUML
- **PlantUML JAR** at `/plantuml/plantuml.jar`
- **Mermaid CLI** (`mmdc`) - renders Mermaid diagrams from the command line
- **Puppeteer config** at `/plantuml/puppeteer-config.json` - headless Chrome flags for `mmdc`
- **Chromium dependencies** - system libraries required by Puppeteer's bundled Chromium
- **Chromium for Puppeteer** in `/usr/local/share/puppeteer`, which belongs to the `puppeteer` group. The feature creates that group and adds the remote user to it, so the cache stays writable when the dev container CLI changes the user's uid to match the host. Other users need to join the group to write to the browsers the feature installed, and browsers a user downloads later are writable only by that user. The feature sets `PUPPETEER_CACHE_DIR` to that path, so `mmdc` and the remote user's own Puppeteer installs share it. Login shells (`su -`, `sudo -i`) and plain `sudo` clear the variable, so set it again there.
- **Chrome check** - after installing Mermaid CLI, the install extracts any browser download Puppeteer left unextracted (its own extraction silently fails on Node 26) and fails with an error naming the missing Chrome if none is present, instead of leaving `mmdc` unable to render.
- **VS Code extensions** - PlantUML, Mermaid preview/editing, and Markdown support
- **Node.js** (optional) - if not already provided by another feature

### Rendering Diagrams

#### Mermaid

Use the Puppeteer config when rendering with `mmdc`:

```bash
mmdc -p /plantuml/puppeteer-config.json -i input.mmd -o output.svg
```

#### PlantUML

```bash
java -jar /plantuml/plantuml.jar -tsvg input.puml
```

---

## OpenCode

Installs the [OpenCode](https://opencode.ai) V2 CLI for AI-assisted development. It is a standalone native binary, so no Node.js is needed.

### Usage

```json
{
    "features": {
        "ghcr.io/segfallt/dev-container-features/opencode:1": {}
    }
}
```

### Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `version` | string | `latest` | OpenCode V2 version to install (e.g., `latest` or `2.4.2`) |

### Examples

#### Pinned version

```json
{
    "features": {
        "ghcr.io/segfallt/dev-container-features/opencode:1": {
            "version": "2.4.1"
        }
    }
}
```

An unknown version fails the build. Pinning only controls the version installed at build time; the remote user can still run `opencode upgrade` without root.

### What's Installed

- **OpenCode V2 CLI** (`opencode`) - installed for the remote user in `~/.opencode/bin` and linked to `/usr/local/bin/opencode`, so it is on `PATH` in every shell, including non-interactive `docker exec`
- **curl, tar, ca-certificates** - only if missing from the base image (requires `apt-get`)

OpenCode configuration, permissions and `AGENTS.md` are not set up by this feature.

---

## Development

Prerequisites: Node.js 24, Docker, `jq`, and [shellcheck v0.11.0](https://github.com/koalaman/shellcheck/releases/tag/v0.11.0) (exactly this version, so every CI system gives the same verdict; `ci/lint.sh` refuses any other).

```bash
npm ci                      # installs the pinned devcontainer CLI and ajv-cli (see package.json)
ci/lint.sh                  # shellcheck (warning level) on all scripts, strict JSON parse of metadata and scenarios
ci/validate.sh              # validate src/*/devcontainer-feature.json against the vendored schema
ci/generate-docs.sh         # regenerate src/*/README.md from the devcontainer-feature.json files (needs no Docker)
ci/check-docs.sh            # fail if any src/*/README.md is stale or missing (what CI runs)
ci/test.sh                  # test every feature
ci/test.sh claude-code      # test one feature (any number of names)
ci/test.sh --changed-since "$(git merge-base origin/main HEAD)"   # test only the features this branch can affect (what an MR pipeline runs; needs full git history)
ci/changed-features.sh "$(git merge-base origin/main HEAD)"       # print those features, one per line
ci/check-version-bump.sh "$(git merge-base origin/main HEAD)"   # fail if a changed feature kept its version (needs full git history)
ci/check-version-bump.test.sh               # self-test of that check, in a throwaway git repo
ci/changed-features.test.sh                 # self-test of ci/changed-features.sh and ci/test.sh --changed-since, in a throwaway git repo
```

Any change under `src/<feature>/` other than `README.md` and `NOTES.md` needs a higher `version` (plain `x.y.z`) in that feature's `devcontainer-feature.json`; CI enforces it with `ci/check-version-bump.sh`. A new or removed feature needs no bump. Compare against the merge base, as above, not against `origin/main` itself: if `main` has moved on since you branched, a plain `origin/main` comparison shows its newer versions as lowered.

`src/*/README.md` are generated, so do not edit them by hand. After changing any `devcontainer-feature.json`, run `ci/generate-docs.sh` and commit the result; CI fails with the diff otherwise. Put hand-written feature docs in `src/<feature>/NOTES.md`, which the generator embeds, or in this README.

Install shellcheck v0.11.0 from the release tarball, checked against the same SHA-256 that CI pins (the version in your distro's package manager is probably different):

```bash
archive=shellcheck-v0.11.0.linux.x86_64.tar.xz
curl -fsSLO "https://github.com/koalaman/shellcheck/releases/download/v0.11.0/${archive}"
echo "8c3be12b05d5c177a04c29e3c78ce89ac86f1595681cab149b65b97c4e227198  ${archive}" | sha256sum -c -
tar -xJf "${archive}" && sudo install shellcheck-v0.11.0/shellcheck /usr/local/bin/shellcheck
```

`npm audit` reports a high-severity advisory (GHSA-8gh8-hqwg-xf34, `fast-json-patch`) under `ajv-cli`. It is known and accepted: ajv-cli only uses that code for `--changes` and `migrate`, `ci/validate.sh` calls neither, and its inputs are trusted files in this repo.

`ci/test.sh` builds one container with every selected feature at default options on `ubuntu:24.04` and runs `test/<feature>/test.sh` in it. It then runs each scenario in `test/<feature>/scenarios.json`. Any failed check makes it exit non-zero. Docker builds are slow, so a full run can take a long time.

---

## Publishing

GitLab is the source of truth. Every merge request, and every push to `main`, runs the GitLab pipeline (`.gitlab-ci.yml`, one job per check), which calls the same `ci/` scripts as above. Once a Maintainer enables "Pipelines must succeed" on the project, a failed pipeline blocks the merge. GitHub is a downstream mirror: after a merge, `main` is pushed to it by hand, and GitHub Actions then publish the features to GHCR (GitHub Container Registry).

Merge request pipelines test only the features the change can affect, and skip the feature tests when none is affected (a change to this README or to a lint or validation script, for example); `main` pipelines still test every feature before the release tags are created. A change under `src/<feature>/` or `test/<feature>/` affects that feature, except `src/<feature>/README.md` and `NOTES.md`. A change to a shared test input (`ci/test.sh`, `ci/changed-features.sh`, `package.json`, `package-lock.json`, `.gitlab-ci.yml`, `.gitattributes`) tests every feature.

Consumers reference features using semantic versioning:

- `ghcr.io/segFallt/dev-container-features/<feature>:1` - latest v1.x.x
- `ghcr.io/segFallt/dev-container-features/<feature>:1.0` - latest v1.0.x
- `ghcr.io/segFallt/dev-container-features/<feature>:1.0.0` - exact version

The version in each `src/<feature>/devcontainer-feature.json` determines the published tag. Bump it to release a new version.

Publishing runs on GitHub (`.github/workflows/release.yaml`) on every push to `main`, one run at a time. It installs the pinned tooling, runs `ci/validate.sh`, and only then runs `ci/publish.sh ghcr.io segfallt/dev-container-features`. Features are published to `ghcr.io/segfallt/dev-container-features/<feature>`; versions that already exist are skipped, so a re-run is safe. The workflow has `contents: read` and only the publish job has `packages: write`. It creates no commits and no git tags. To try it without GitHub, run a scratch registry (`docker run -d -p 5000:5000 registry:2`) and `ci/publish.sh localhost:5000 test/dcf`.

### Release tags

The GitLab `main` pipeline creates the release tag `feature_<id>_<version>` for every feature version that has none yet (`tag-release` job, `ci/tag-release.sh`). Existing tags are never moved, so an unchanged feature keeps its tag on an older commit. Merge request pipelines create no tags, and the GitHub release workflow does not tag either.

To release, once the GitLab `main` pipeline, including `tag-release`, is green, push `main` and the tags to GitHub:

```bash
git fetch origin main --tags --force && git push github origin/main:main 'refs/tags/feature_*:refs/tags/feature_*'
```

GitLab is the source of truth for tags. `--force` on the fetch only lets it replace stale local tags; the push is not forced, so it never moves a tag that already exists on GitHub. Keep it that way: do not copy `--force` onto the push.

Maintainer setup: the `tag-release` job needs the CI/CD variable `RELEASE_TOKEN` (`.gitlab-ci.yml` hands it to `ci/tag-release.sh` as `RELEASE_TAG_TOKEN`), a project access token with the `api` scope (the Tags API rejects `write_repository`) and the Developer role. Mark the variable masked and protected, and put the token's expiry date in its description. Project access tokens expire within 365 days, so rotate it before then. Without the variable the `tag-release` job fails with `RELEASE_TAG_TOKEN is not set`, which is the script's name for it. Do not also create a CI/CD variable named `RELEASE_TAG_TOKEN`: a project variable of that name takes precedence over the mapping in `.gitlab-ci.yml`.
