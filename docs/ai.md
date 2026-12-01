# APM Skills

[APM](https://github.com/microsoft/apm) installs shared skills directly into
`~/.agents/skills/<name>`, where Pi reads them. The Pi sync script does not run APM.
The `native-web-search` and `gemini-web-search` skills come from the
`John-Lin/pi-extension` package in [`pi/packages.json`](../pi/packages.json)
instead. Do not install them with APM.

## First-Time Setup

Install [APM](https://github.com/microsoft/apm) first (on macOS:
`brew install microsoft/apm/apm`). APM's default user-scope manifest is
`~/.apm/apm.yml` (under `APM_HOME` if set). This repository's
[`apm/apm.yml`](../apm/apm.yml) is a reference copy; nothing syncs it
automatically. From the repository root, bootstrap only if the user manifest
is absent:

```bash
apm_home="${APM_HOME:-$HOME/.apm}"
manifest="$apm_home/apm.yml"
if [ -e "$manifest" ] || [ -L "$manifest" ]; then
  printf 'Leaving existing manifest alone: %s\n' "$manifest"
  printf 'After reviewing it, run apm install --global to install or retry.\n'
else
  mkdir -p "$apm_home" &&
    (set -C; cat < apm/apm.yml > "$manifest") &&
    apm install --global
fi
```

If the manifest already exists, review it and add any shared entries you want
before running `apm install --global` yourself. Do not replace an existing
manifest with this reference copy. If bootstrap created the manifest but the
install failed, fix the reported error and run `apm install --global` directly;
rerunning the bootstrap block will leave the manifest alone and skip the install.

The manifest explicitly sets `targets: [agent-skills]` so APM deploys to
`~/.agents/skills/` even on a fresh machine, without inferring other targets
from existing configuration directories. The QMD skill also requires the
[QMD CLI or an MCP server](https://github.com/tobi/qmd); deploying the skill
file alone does not set up either.

## Day-to-Day Commands

```bash
apm install --global OWNER/REPO --skill SKILL_NAME  # add a skill
apm outdated --global                               # check for updates
apm update --global                                 # update dependencies
apm uninstall --global OWNER/REPO                   # remove a dependency
```

After editing the manifest, run `apm install --global` to apply it and prune
copies for removed dependencies or targets. `~/.apm/apm.lock.yaml` records the
resolved commits for repeatable installs. Use `path:` in the manifest to select
a standalone skill directory from a larger repository, and `ref:` to pin an
upstream tag or commit.

To share a manifest change, edit the tracked `apm/apm.yml` directly and review
the diff before committing. Do not copy your user-scope manifest back into
this repository: it may contain internal repository references or personal
configuration.
