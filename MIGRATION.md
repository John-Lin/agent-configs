# Migration: skills CLI → apm

Run once per machine. The tracked apm manifest deploys real directories under
`~/.agents/skills/` and does not target Claude Code. apm refuses to deploy over
a symlink (`Skill destination ... is a symlink -- refusing to deploy`), so remove
the old skills CLI links from the shared directory before installing.

```bash
find ~/.agents/skills -maxdepth 1 -type l \
  -lname '*/.agents/skills/*' -delete

rm -f ~/.agents/.skill-lock.json          # state file of the CLI being replaced

mkdir -p ~/.apm
cp ~/workspace/agent-configs/apm/apm.yml ~/.apm/apm.yml   # adjust to your clone
apm install --global
```

The old copies under `~/.agents/skills/` are overwritten in place by the install;
skills you added by hand are untouched because apm only reconciles what its
lockfile records.

From here on skills are managed with `apm` directly — see `docs/ai.md`.
