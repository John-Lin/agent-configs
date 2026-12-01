#!/bin/bash

# Sync Pi's instructions and shared package declarations, not installed resources.
set -euo pipefail
umask 077

fail() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

case "$#:${1-}" in
	0:|1:--yes|1:--check) ;;
	*) fail "Usage: $0 [--yes | --check]" ;;
esac

command -v jq >/dev/null || fail 'Install jq first.'
repo_root=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
manifest="$repo_root/pi/packages.json"

json_rules='
	# jq accepts non-JSON tokens such as NaN and 01. Check unquoted tokens before parsing.
	def read_json:
		if all(gsub("\"(?:[^\"\\\\]|\\\\.)*\""; " ") | splits("[\\[\\]{},: \\t\\r\\n]+");
			test("\\A(?:true|false|null|-?(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?(?:[Ee][+-]?[0-9]+)?)?\\z"))
		then try fromjson catch error("expected one valid JSON value")
		else error("invalid JSON token") end;
'
package_rules='
	def source: type == "string" and test("\\S");
	def package:
		if type == "string" then source
		elif type == "object" then
			(.source | source)
			and (if has("autoload") then (.autoload | type == "boolean") else true end)
			and all(to_entries[] | select(.key | IN("extensions", "skills", "prompts", "themes")) | .value;
				type == "array" and all(.[]; type == "string"))
		else false end;
	def packages: type == "array" and all(.[]; package);
'

read_manifest() {
	jq -RsS "$json_rules$package_rules"'
		read_json | if packages then . else error("expected an array of valid Pi packages") end
	' "$manifest" || fail "Invalid package manifest: $manifest"
}

if [[ ${1-} == --check ]]; then
	read_manifest >/dev/null
	exit 0
fi

agent_dir=${PI_CODING_AGENT_DIR:-${HOME:?HOME must be set}/.pi/agent}
case "$agent_dir" in
	\~|\~/*) agent_dir="${HOME:?HOME must be set}${agent_dir#\~}" ;;
esac

scratch=$(mktemp -d)
staged=()
cleanup() {
	if ((${#staged[@]})); then rm -f -- "${staged[@]}"; fi
	rm -rf -- "$scratch"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$scratch/current" "$scratch/incoming"
read_manifest > "$scratch/incoming-packages.json"

reject_unsafe_target() {
	if [[ -L $1 || ( -e $1 && ! -f $1 ) ]]; then
		fail "Refusing to sync a symlink or non-regular file: $1"
	fi
}

# Keep the exact inputs used for the preview so a stale approval cannot replace them.
for name in AGENTS.md settings.json; do
	target="$agent_dir/$name"
	reject_unsafe_target "$target"
	if [[ -f $target ]]; then cp -- "$target" "$scratch/current/$name"; fi
done

base="$repo_root/agents-md/AGENTS.base.md"
personal="$repo_root/agents-md/AGENTS.personal.md"
[[ -f $base ]] || fail "Missing regular instructions file: $base"
cat -- "$base" > "$scratch/incoming/AGENTS.md"
if [[ -e $personal || -L $personal ]]; then
	[[ -f $personal ]] || fail "Expected a regular instructions file: $personal"
	{ printf '\n'; cat -- "$personal"; } >> "$scratch/incoming/AGENTS.md"
fi

settings="$scratch/current/settings.json"
if [[ -f $settings ]]; then
	jq -RsS "$json_rules$package_rules"'
		read_json | if type == "object" and (if has("packages") then (.packages | packages) else true end)
		then .packages
		else error("expected one settings object with valid Pi packages") end
	' < "$settings" > "$scratch/current-packages.json" || fail "Invalid settings: $agent_dir/settings.json"
else
	settings=/dev/null
	: > "$scratch/current-packages.json"
fi

show_diff() {
	local status=0
	diff -u -L "current $3" -L "incoming $3" "$1" "$2" || status=$?
	((status <= 1)) || fail "Unable to show diff for $3"
}

changes=()
current_agents="$scratch/current/AGENTS.md"
if [[ ! -f $current_agents ]]; then current_agents=/dev/null; fi
if [[ $current_agents == /dev/null ]] || ! cmp -s -- "$current_agents" "$scratch/incoming/AGENTS.md"; then
	changes+=(AGENTS.md)
	show_diff "$current_agents" "$scratch/incoming/AGENTS.md" "$agent_dir/AGENTS.md"
fi
same_packages=$(jq -n --slurpfile current "$scratch/current-packages.json" \
	--slurpfile incoming "$scratch/incoming-packages.json" '$current[0] == $incoming[0]')
if [[ $same_packages == false ]]; then
	changes+=(settings.json)
	jq -s --slurpfile packages "$scratch/incoming-packages.json" \
		'(.[0] // {}) | .packages = $packages[0]' "$settings" > "$scratch/incoming/settings.json"
	show_diff "$scratch/current-packages.json" "$scratch/incoming-packages.json" "$agent_dir/settings.json (packages)"
fi
if ((${#changes[@]} == 0)); then
	printf 'Pi configuration is already up to date in %s.\n' "$agent_dir"
	exit 0
fi

if [[ ${1-} != --yes ]]; then
	printf 'Apply these Pi configuration changes? [y/N] ' >&2
	if ! IFS= read -r answer; then
		printf '\nNo confirmation received; nothing changed.\n' >&2
		exit 0
	fi
	printf '\n' >&2
	case "$answer" in
		[Yy]|[Yy][Ee][Ss]) ;;
		*) printf 'Declined; nothing changed.\n'; exit 0 ;;
	esac
fi

check_unchanged() {
	local target="$agent_dir/$1" before="$scratch/current/$1"
	reject_unsafe_target "$target"
	if [[ -e $target || -e $before ]]; then
		cmp -s -- "$before" "$target" || fail "$target changed during sync; rerun to review the new diff."
	fi
}

for name in AGENTS.md settings.json; do check_unchanged "$name"; done
mkdir -p -- "$agent_dir"
# Stage both candidates before installing either. Only each individual rename is atomic.
for name in "${changes[@]}"; do
	target="$agent_dir/$name"
	tmp=$(mktemp -- "$agent_dir/.$name.XXXXXX")
	staged+=("$tmp")
	cat -- "$scratch/incoming/$name" > "$tmp"
	if [[ -f $target ]]; then
		mode=$(stat -c '%a' -- "$target" 2>/dev/null || stat -f '%Lp' -- "$target")
		chmod "$mode" "$tmp"
	fi
done
for i in "${!changes[@]}"; do
	name=${changes[i]}
	check_unchanged "$name"
	mv -f -- "${staged[i]}" "$agent_dir/$name"
	printf 'Updated %s\n' "$agent_dir/$name"
done
