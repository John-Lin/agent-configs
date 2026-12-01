#!/bin/bash

# Verify that package sync rejects invalid manifests before writing settings.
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
printf 'Package sync validation passed.\n'
