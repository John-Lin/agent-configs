# agent-configs

Personal [Pi](https://pi.dev/) package declarations, managed with `make`.
[Pi instructions](https://github.com/John-Lin/chezmoi-dotfiles/blob/main/docs/pi.md) are managed with chezmoi.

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

## Common Commands

- `make check-syntax` validates the Pi package manifest with `jq`.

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

## Requirements

- macOS or Linux, Pi, Git, Make, and `jq`
- `bun` if required by your Pi packages

## License

MIT
