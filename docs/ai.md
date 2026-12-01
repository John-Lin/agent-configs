# APM Skills

[APM](https://github.com/microsoft/apm) installs shared skills directly into
`~/.agents/skills/<name>`, where Pi reads them; `make` does not manage them.
The `native-web-search` and `gemini-web-search` skills come from the
`John-Lin/pi-extension` package in [`pi/packages.json`](../pi/packages.json)
instead. Do not install them with APM.

## First-Time Setup

APM's default user-scope manifest is `~/.apm/apm.yml`. This repository's
[`apm/apm.yml`](../apm/apm.yml) is a reference copy; nothing syncs it
automatically. On a new machine, run this from the repository root only if no
manifest exists:

```bash
mkdir -p ~/.apm && cp -n apm/apm.yml ~/.apm/apm.yml && apm install --global
```

**Do not overwrite a work machine's manifest with this copy.** A work manifest
can list internal repositories that must not be copied back or committed here.

The manifest explicitly sets `targets: [agent-skills]` so APM deploys to
`~/.agents/skills/` even on a fresh machine, without inferring other targets
from existing configuration directories.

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

To record changes to your **personal** manifest, run
`cp ~/.apm/apm.yml apm/apm.yml` from the repository root and review the diff
before committing.
