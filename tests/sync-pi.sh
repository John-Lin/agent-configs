#!/bin/bash

# Exercise Pi sync in a disposable repo and HOME. Run with: bash tests/sync-pi.sh
set -euo pipefail
umask 022

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
[[ -f $repo_root/scripts/sync-pi.py ]]
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
trap 'printf "Pi sync test failed at line %s\n" "$LINENO" >&2' ERR
fixture="$scratch/test repo"
mkdir -p "$fixture"/{pi,scripts}
cp "$repo_root/scripts/sync-pi.py" "$fixture/scripts/"
manifest="$fixture/pi/packages.json"
sync_script="$fixture/scripts/sync-pi.py"
export HOME="$scratch/test home" PI_CODING_AGENT_DIR= UV_CACHE_DIR="$scratch/uv-cache"
mkdir "$HOME"
cd "$scratch"
agent="$HOME/.pi/agent"
agents="$agent/AGENTS.md"
settings="$agent/settings.json"
output="$scratch/output"

sync_pi() { uv run "$sync_script" "$@"; }

reject() {
	local message=$1
	shift
	if sync_pi "$@" </dev/null > "$output" 2>&1 || ! grep -Fq "$message" "$output"; then
		printf 'Expected sync to fail with %s; got:\n' "$message" >&2
		cat "$output" >&2
		return 1
	fi
}

omit() {
	if grep -En "$1" "$output"; then
		printf 'Found unexpected output matching %s.\n' "$1" >&2
		return 1
	fi
}

mode_of() { stat -c '%a' -- "$1" 2>/dev/null || stat -f '%Lp' -- "$1"; }
inode_of() { stat -c '%i' -- "$1" 2>/dev/null || stat -f '%i' -- "$1"; }

for json in '{"source":"./local"}' $'[]\n[]' '[{"source":}]' '[42]' '[""]' '[{"skills":[]}]' \
	'[{"source":"./local","extensions":[false]}]' '[{"source":"./local","autoload":"false"}]' \
	'[{"source":"./local","custom":+1}]'; do
	printf '%s\n' "$json" > "$manifest"
	reject 'Invalid package manifest' --check
	reject 'Invalid package manifest' --yes
	[[ ! -e $HOME/.pi ]]
done
cp "$repo_root/pi/packages.json" "$manifest"
sync_pi --check > "$output" 2>&1
[[ ! -s $output && ! -e $HOME/.pi ]]

# A default sync on a clean HOME is private and creates exactly the requested data.
sync_pi --yes </dev/null > "$output" 2>&1
grep -Fq -- "+++ incoming $settings (packages)" "$output"
omit 'Apply these|AGENTS\.md'
jq -e --slurpfile manifest "$manifest" '. == {packages: $manifest[0]}' "$settings" >/dev/null
[[ $(mode_of "$settings") == 600 && ! -e $agents ]]
[[ ! -e $HOME/.apm && ! -e $HOME/.agents ]]

# Semantically identical packages must not reformat or replace compact settings.
jq -c '. + {theme: "dark"}' "$settings" > "$scratch/compact.json"
cp "$scratch/compact.json" "$settings"
before_inode=$(inode_of "$settings")
sync_pi </dev/null > "$output" 2>&1
grep -Fq 'already up to date' "$output"
[[ $before_inode == "$(inode_of "$settings")" && ! -e $agents ]]
cmp -s "$scratch/compact.json" "$settings"

# Approval covers only packages; chezmoi owns the existing instructions.
printf '%s\n' 'Keep local instructions.' > "$agents"
agents_inode=$(inode_of "$agents")
printf '%s\n' '{"theme":"dark","extra":{"token":"do-not-preview","values":[null,true,-37.5e-2,"\"NaN\" and 01"]},"packages":["./local"]}' > "$settings"
chmod 600 "$settings"
cp "$agents" "$scratch/old-agents"
cp "$settings" "$scratch/old-settings"
sync_pi <<< n > "$output" 2>&1
grep -Fq -- "+++ incoming $settings (packages)" "$output"
grep -Fq './local' "$output"
[[ $(grep -Fc 'Apply these' "$output") == 1 ]]
omit 'do-not-preview|Updated |AGENTS\.md'
grep -Fq 'Declined; nothing changed.' "$output"
cmp -s "$scratch/old-agents" "$agents"
cmp -s "$scratch/old-settings" "$settings"
sync_pi </dev/null > "$output" 2>&1
grep -Fq 'No confirmation received; nothing changed.' "$output"
omit 'Updated '
cmp -s "$scratch/old-agents" "$agents"
cmp -s "$scratch/old-settings" "$settings"

# A settings edit made while the prompt waits must not be lost on approval.
mkfifo "$scratch/answers"
sync_pi < "$scratch/answers" > "$output" 2>&1 &
sync_pid=$!
exec 3> "$scratch/answers"
for ((i = 0; i < 100; i++)); do
	if grep -Fq 'Apply these' "$output"; then break; fi
	sleep 0.05
done
grep -Fq 'Apply these' "$output"
jq -c '.theme = "light"' "$settings" > "$scratch/newer-settings"
cp "$scratch/newer-settings" "$settings"
printf 'y\n' >&3
exec 3>&-
if wait "$sync_pid"; then
	printf 'Sync accepted a stale approval.\n' >&2
	exit 1
fi
grep -Fq 'changed during sync; rerun' "$output"
cmp -s "$scratch/old-agents" "$agents"
cmp -s "$scratch/newer-settings" "$settings"

sync_pi <<< y > "$output" 2>&1
cmp -s "$scratch/old-agents" "$agents"
[[ $(inode_of "$agents") == "$agents_inode" ]]
omit 'AGENTS\.md'
jq -e --slurpfile manifest "$manifest" --slurpfile before "$scratch/newer-settings" \
	'.packages == $manifest[0] and del(.packages) == ($before[0] | del(.packages))' "$settings" >/dev/null
[[ $(mode_of "$settings") == 600 ]]

# Preserve a non-default settings mode too.
printf '%s\n' '{"theme":"dark","precise":0.12345678901234567890123456789,"large":900719925474099312345,"negativeZero":-0}' > "$settings"
chmod 640 "$settings"
sync_pi --yes > "$output" 2>&1
[[ $(mode_of "$settings") == 640 ]]
jq -e --slurpfile manifest "$manifest" \
	'del(.precise, .large, .negativeZero) == {theme: "dark", packages: $manifest[0]}' "$settings" >/dev/null
# Check the written tokens without passing them through jq's number parser.
grep -Eq '"precise":[[:space:]]*0\.12345678901234567890123456789[[:space:]]*,' "$settings"
grep -Eq '"large":[[:space:]]*900719925474099312345[[:space:]]*,' "$settings"
grep -Eq '"negativeZero":[[:space:]]*-0[[:space:]]*,' "$settings"
[[ -z $(find "$agent" -name '.AGENTS.md.*' -o -name '.settings.json.*') ]]

# Invalid settings must never change either live file.
for json in '' '[]' '{"theme":}' $'{}\n{}' '{"volume":NaN}' '{"volume":Infinity}' \
	'{"volume":-Infinity}' '{"volume":01}' \
	'{"packages":null}' '{"packages":[{"source":false}]}'; do
	printf '%s\n' "$json" > "$settings"
	cp "$settings" "$scratch/invalid-settings"
	reject 'Invalid settings' --yes
	cmp -s "$scratch/old-agents" "$agents"
	cmp -s "$scratch/invalid-settings" "$settings"
done
# Ignore a dangling instructions link even when updating packages.
rm "$agents"
ln -s "$scratch/missing-instructions" "$agents"
printf '%s\n' '{"packages":["./local"]}' > "$settings"
sync_pi --yes > "$output" 2>&1
[[ -L $agents && ! -e $scratch/missing-instructions ]]
[[ $(readlink "$agents") == "$scratch/missing-instructions" ]]
omit 'AGENTS\.md'
jq -e --slurpfile manifest "$manifest" '.packages == $manifest[0]' "$settings" >/dev/null

# Refuse live and dangling settings links and non-regular settings files.
rm "$settings"
ln -s "$scratch/old-settings" "$settings"
reject "non-regular file: $settings" --yes
[[ -L $settings ]]
rm "$settings"
ln -s "$scratch/missing.json" "$settings"
reject "non-regular file: $settings" --yes
[[ -L $settings && ! -e $scratch/missing.json ]]
rm "$settings"
mkdir "$settings"
reject "non-regular file: $settings" --yes
rmdir "$settings"

export HOME="$scratch/other home" PI_CODING_AGENT_DIR='custom agent'
mkdir "$HOME"
sync_pi --yes </dev/null > "$output" 2>&1
[[ ! -e 'custom agent/AGENTS.md' ]]
jq -e --slurpfile manifest "$manifest" '. == {packages: $manifest[0]}' 'custom agent/settings.json' >/dev/null
[[ ! -e $HOME/.pi ]]
printf 'Pi sync behavior passed.\n'
