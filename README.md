# agent-configs

Personal configuration for AI coding agents (Claude Code and pi) and the
Claude status line, managed with `make`; shared skills are managed separately
with [apm](https://github.com/microsoft/apm). Split out of my
[dotfiles](https://github.com/John-Lin/dotfiles) so editor/shell/desktop config
and agent config can evolve independently.

## Quick Start

```bash
git clone https://github.com/John-Lin/agent-configs ~/agent-configs
cd ~/agent-configs

# Show available install targets
make sync

# Common installs
make sync-claude
make sync-pi
```

Most sync targets fail fast if the destination already contains unmanaged files
or symlinks. Use the corresponding `*-force` target only when you explicitly
want to replace local contents.

## Common Commands

```bash
make sync-claude        # Claude Code config (CLAUDE.md→AGENTS.md, settings.json, agents)
make sync-ccstatusline  # ccstatusline config
make sync-pi            # pi canonical AGENTS.md + packages injection

make sync-agents-md-force  # regenerate canonical AGENTS.md only (after editing AGENTS.personal.md)
make sync-claude-force
make sync-pi-force

make check-syntax
make clean
```

- `make check-syntax` validates JSON and YAML configuration files.
- `make clean` removes configuration managed by this project while preserving
  unrelated local files.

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

- `agents-md/` - shared, tool-neutral instruction source (canonical `AGENTS.md`)
- `claude/` - Claude Code config and local override templates
- `ccstatusline/` - Claude status line config
- `pi/` - pi shared packages
- `docs/ai.md` - agent overview, Claude settings, MCP setup

## Personal Overrides

Personal overrides are not tracked by this repository:

- `agents-md/AGENTS.personal.md` (merged into the canonical `~/.pi/agent/AGENTS.md`)
- `claude/claude_settings.personal.json` (merged into `~/.claude/settings.json`)

Both files are gitignored. Copy them to a new machine before syncing if you
want to keep your overrides; otherwise, sync uses the tracked base and template.

The shared instructions live in the canonical `~/.pi/agent/AGENTS.md` (pi owns
it). Claude Code reads them through the `~/.claude/CLAUDE.md` symlink. Both
`make sync-claude` and `make sync-pi` regenerate the canonical file as needed.

The `native-web-search` and `gemini-web-search` skills are managed by pi via
`pi/packages.json` and enabled by `make sync-pi`. Do not also install them with
apm. See [the migration steps](docs/ai.md#move-the-web-search-skills-from-apm-to-pi)
if they are already installed with apm.

Shared skills are **not** managed by make. They are installed with
[apm](https://github.com/microsoft/apm) directly, into `~/.agents/skills/<name>`
(read natively by pi) and `~/.claude/skills/<name>` (the only skill directory
Claude Code discovers):

```bash
mkdir -p ~/.apm && cp apm/apm.yml ~/.apm/apm.yml   # new machine
apm install --global
```

`apm/apm.yml` here is a tracked reference copy of `~/.apm/apm.yml`, which is
where apm actually reads from. Copy it in either direction by hand; nothing
syncs it. Machines diverge on purpose — a work machine's manifest can name
internal repositories that must not be committed. See `docs/ai.md`.

Moving a machine off the previous skills CLI? See `MIGRATION.md`.

Detailed setup:
- `claude/README.md`
- `docs/ai.md`

## Requirements

- macOS or Linux
- Git, Make, GNU Stow (for ccstatusline)
- `jq`
- `yq` (mikefarah v4, `brew install yq` — used by `make check-syntax`)
- `apm` (`brew install microsoft/apm/apm` — installs skills, outside make)
- `bun` if required by the locally installed agent runtimes
- Python 3 (used by `make check-syntax`)

## License

MIT
