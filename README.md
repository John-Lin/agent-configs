# agent-configs

Personal [Pi](https://pi.dev/) package declarations.
[Pi instructions](https://github.com/John-Lin/chezmoi-dotfiles/blob/main/docs/pi.md) are managed by chezmoi. Shared skills are managed separately; see [APM setup and usage](docs/ai.md).

## Quick Start

Install Pi, Git, and [uv](https://docs.astral.sh/uv/) on macOS or Linux.

```bash
git clone https://github.com/John-Lin/agent-configs ~/agent-configs
cd ~/agent-configs
uv run scripts/sync-pi.py
```

The script uses Python 3.11 or newer. `uv` can fetch Python and the pinned
`simplejson` dependency on the first run if they are not already available.

The script sets only the `packages` field in `settings.json` under
`$PI_CODING_AGENT_DIR` if set and nonempty, or `~/.pi/agent` otherwise.
Other settings values are preserved, although `settings.json` may be
reformatted. The script does not touch `AGENTS.md`, restore sign-ins or
session history, install packages, or run APM.

Review the diff and enter `y` to apply it. Declining or closing input leaves
`settings.json` alone, and unchanged settings are not rewritten.
Approval replaces the **entire `packages` array** with `pi/packages.json`;
to keep local-only packages, decline and add the shared entries manually.
The file is replaced atomically. If it changes while you are reviewing the
diff, rerun to review the new input.

Use `uv run scripts/sync-pi.py --yes` only if you deliberately want to skip
confirmation, or `uv run scripts/sync-pi.py --check` to validate the package
manifest without touching your configuration.

After syncing, start Pi (or use `/reload` if it's running) and check for
package installation warnings. Use `/login` to sign in separately if needed.
`pi list` shows configured packages, not whether installation succeeded.

## Git Hooks

If you use mise, install prek and uv and enable the local pre-commit hooks:

```bash
mise install
mise exec -- prek install
mise exec -- prek run --all-files
```

CI runs the same hooks for syntax checks, workflow linting, Python linting
(including import order), Python formatting checks, and validation of
`pi/packages.json`. The Ruff hooks do not rewrite files.

CI also runs the Pi sync test in a temporary home directory. The test driver
requires Bash and `jq`:

```bash
mise exec -- bash tests/sync-pi.sh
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

## License

MIT
