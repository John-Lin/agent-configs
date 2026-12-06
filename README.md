# agent-configs

Personal [Pi](https://pi.dev/) package declarations, managed with `make`.
[Pi instructions](https://github.com/John-Lin/chezmoi-dotfiles/blob/main/docs/pi.md) are managed with chezmoi.
Shared skills are managed separately with [APM](https://github.com/microsoft/apm).

## Quick Start

```bash
git clone https://github.com/John-Lin/agent-configs ~/agent-configs
cd ~/agent-configs
make sync-pi
```

`make sync-pi` injects the package list from `pi/packages.json` into
`~/.pi/agent/settings.json`. If the lists differ,
it shows a diff and replaces the **entire `packages` array** only after you
confirm. Other settings stay untouched. To keep local-only packages, decline
and merge the shared entries you want into your settings manually.

For first-time setup and day-to-day management of shared skills, see
[APM skills](docs/ai.md).

## Common Commands

- `make check-syntax` checks the package manifest with `jq` and the APM manifest
  with `yq` if installed.

## Git Hooks

If you use mise, install prek and enable the local pre-commit hooks:

```bash
mise install
mise exec -- prek install
mise exec -- prek run --all-files
```

CI runs the same hooks for syntax checks, workflow linting, and validation of
`pi/packages.json`. It also runs the package sync test, which you can run locally:

```bash
bash tests/sync-pi-packages.sh
```

## Workflow Dependencies

GitHub's [`gh-actions-lock`](https://github.com/github/gh-actions-lock) extension
generates `.github/workflows/actions.lock`, pinning direct and transitive Actions
dependencies to commits. The `verify-lockfile` workflow checks the lockfile and
its pins against GitHub.

After adding a workflow or changing any `uses:` reference, run these commands
from the repository root with an authenticated GitHub CLI:

```bash
gh extension install github/gh-actions-lock  # once per machine
gh actions-lock
gh actions-lock --verify
```

Review and commit the workflow and lockfile changes together. Do not edit the
lockfile by hand.

## Repo Layout

- `pi/` — shared Pi packages
- `apm/apm.yml` — reference manifest for shared skills
- `docs/ai.md` — APM setup and skills workflow

## Requirements

- macOS or Linux, Pi, Git, Make, and `jq`
- Mike Farah's `yq` v4 (`brew install yq`) for the YAML syntax check
- `apm` (`brew install microsoft/apm/apm`) for shared skills
- `bun` if required by your Pi packages

## License

MIT
