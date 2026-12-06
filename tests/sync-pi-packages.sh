#!/bin/bash

# Verify manifest validation and that package sync leaves instructions alone.
# Run with: bash tests/sync-pi-packages.sh
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

sync_script="$repo_root/scripts/sync-pi-packages.sh"
settings="$scratch/settings.json"
manifest="$scratch/packages.json"

expect_rejection() {
	local output
	if output=$(bash "$sync_script" "$settings" "$manifest" 2>&1); then
		printf 'Expected package sync to reject the manifest: %s\n' "$output" >&2
		return 1
	fi
	if [ "$output" != "Error: $manifest must contain one JSON array of pi packages." ]; then
		printf 'Unexpected validation error: %s\n' "$output" >&2
		return 1
	fi
	if [ -e "$settings" ]; then
		printf 'Package sync wrote settings for an invalid manifest.\n' >&2
		return 1
	fi
}

printf '%s\n' '{"source":"git:github.com/example/package"}' > "$manifest"
expect_rejection

printf '%s\n' '[]' '[]' > "$manifest"
expect_rejection

manifest="$repo_root/pi/packages.json"
bash "$sync_script" "$settings" "$manifest"
jq -e --slurpfile manifest "$manifest" '.packages == $manifest[0]' "$settings" >/dev/null

sync_pi() {
	local output
	if ! output=$(HOME="$scratch/home" make -C "$repo_root" sync-pi 2>&1); then
		printf 'make sync-pi failed:\n%s\n' "$output" >&2
		return 1
	fi
}

agent_dir="$scratch/home/.pi/agent"
instructions="$agent_dir/AGENTS.md"
sync_pi
if [ -e "$instructions" ] || [ -L "$instructions" ]; then
	printf 'Package sync created AGENTS.md.\n' >&2
	exit 1
fi
jq -e --slurpfile manifest "$manifest" '.packages == $manifest[0]' "$agent_dir/settings.json" >/dev/null

printf '# Existing Pi instructions\n' > "$scratch/instructions.md"
cp "$scratch/instructions.md" "$instructions"
sync_pi
if ! cmp -s "$scratch/instructions.md" "$instructions"; then
	printf 'Package sync changed AGENTS.md.\n' >&2
	exit 1
fi
printf 'Package sync validation passed.\n'
