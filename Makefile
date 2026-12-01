# Default target
all: sync

# Recipes use bash-only features (process substitution, [[ ]], read -n).
SHELL := /bin/bash

REPO_ROOT := $(abspath $(CURDIR))

# Shared skills are installed outside make. apm/apm.yml is a tracked reference
# copy of the user-scope manifest; see docs/ai.md for the apm workflow.
SKILLS_MANIFEST := $(REPO_ROOT)/apm/apm.yml

define ensure_safe_symlink
target="$(1)"; source="$(2)"; force_hint="$(3)"; \
if [ -L "$$target" ]; then \
	current="$$(readlink "$$target")"; \
	if [ "$$current" != "$$source" ]; then \
		echo "Error: $$target points to $$current"; \
		echo "   Expected: $$source"; \
		echo "   Remove it manually or run make $$force_hint"; \
		exit 1; \
	fi; \
elif [ -e "$$target" ]; then \
	echo "Error: $$target already exists and is not a symlink managed by this repo"; \
	echo "   Move it away manually or run make $$force_hint"; \
	exit 1; \
fi
endef

define remove_managed_path
target="$(1)"; source="$(2)"; \
if [ -L "$$target" ]; then \
	current="$$(readlink "$$target")"; \
	if [ "$$current" = "$$source" ]; then \
		rm -f "$$target"; \
	else \
		echo "Warning: Skipping unmanaged symlink $$target -> $$current"; \
	fi; \
elif [ -e "$$target" ]; then \
	echo "Warning: Skipping unmanaged path $$target"; \
fi
endef

# Merge base + optional personal instructions into the file at $(1).
# This is the canonical AGENTS.md content, owned by ~/.pi/agent/AGENTS.md.
define build_agents_md
if [ -f "$(REPO_ROOT)/agents-md/AGENTS.personal.md" ]; then \
	echo "  Merging base + personal → AGENTS.md"; \
	{ cat "$(REPO_ROOT)/agents-md/AGENTS.base.md"; echo ""; cat "$(REPO_ROOT)/agents-md/AGENTS.personal.md"; } > "$(1)"; \
else \
	echo "  No AGENTS.personal.md found, using base only"; \
	echo "  Copy AGENTS.personal.md.example → AGENTS.personal.md to customize"; \
	cp "$(REPO_ROOT)/agents-md/AGENTS.base.md" "$(1)"; \
fi
endef

# Merge settings template + optional personal overrides into the file at $(1).
define build_settings
echo "  Generating settings.json..."; \
if [ -f "$(REPO_ROOT)/claude/claude_settings.personal.json" ]; then \
	echo "  Merging template + personal settings.json"; \
	jq -s '.[0] * .[1]' "$(REPO_ROOT)/claude/claude_settings.json.template" "$(REPO_ROOT)/claude/claude_settings.personal.json" > "$(1)"; \
else \
	cp "$(REPO_ROOT)/claude/claude_settings.json.template" "$(1)"; \
fi
endef

# Refuse to clobber a customised file: fail if $(1) already exists and differs
# from the freshly built $(2), pointing the user at the force target $(3).
define assert_no_conflict
if [ -e "$(1)" ] && ! cmp -s "$(2)" "$(1)"; then \
	echo "Error: $(1) already exists with different contents"; \
	echo "   Move it away manually or run make $(3)"; \
	exit 1; \
fi
endef

define remove_managed_file
target="$(1)"; expected="$(2)"; \
if [ -L "$$target" ]; then \
	echo "Warning: Skipping unmanaged symlink $$target"; \
elif [ -e "$$target" ]; then \
	if cmp -s "$$target" "$$expected"; then \
		rm -f "$$target"; \
	else \
		echo "Warning: Skipping unmanaged file $$target"; \
	fi; \
fi
endef

# Shared prerequisites
require-stow:
	@command -v stow >/dev/null 2>&1 || { echo "Error: stow is not installed. Please install it first."; exit 1; }

require-jq:
	@command -v jq >/dev/null 2>&1 || { echo "Error: jq is not installed. Please install it first."; exit 1; }

# Install all configurations (removed automatic installation)
sync:
	@echo "Warning: Please specify which configuration to install:"
	@echo "  make sync-claude        - Install Claude Code configuration"
	@echo "  make sync-ccstatusline  - Install ccstatusline configuration"
	@echo "  make sync-pi            - Install pi configuration (AGENTS.md + settings.json)"
	@echo ""
	@echo "Shared skills are installed with apm; pi package skills use make sync-pi. See docs/ai.md."

# Generate the canonical instructions file at ~/.pi/agent/AGENTS.md.
# pi owns this file; Claude Code symlinks to it. Every sync target that needs
# the instructions depends on this so the canonical file always exists.
sync-agents-md:
	@echo "Generating canonical AGENTS.md (~/.pi/agent/AGENTS.md)..."
	@set -e; \
	mkdir -p ~/.pi/agent; \
	tmp_agents="$$(mktemp /tmp/agents-md.XXXXXX)"; \
	trap 'rm -f "$$tmp_agents"' EXIT; \
	$(call build_agents_md,$$tmp_agents); \
	if [ -e "$${HOME}/.pi/agent/AGENTS.md" ] && [ ! -L "$${HOME}/.pi/agent/AGENTS.md" ] && ! cmp -s "$$tmp_agents" "$${HOME}/.pi/agent/AGENTS.md"; then \
		echo "Error: $${HOME}/.pi/agent/AGENTS.md already exists with different contents"; \
		echo "   Move it away manually or run make sync-agents-md-force"; \
		exit 1; \
	fi; \
	mv "$$tmp_agents" "$${HOME}/.pi/agent/AGENTS.md"

# Regenerate the canonical AGENTS.md, replacing an existing real file. Use after
# editing AGENTS.personal.md when ~/.pi/agent/AGENTS.md is already a real file.
# Unlike sync-pi-force, this touches only the instructions, not settings.json.
sync-agents-md-force:
	@echo "Regenerating canonical AGENTS.md (force)..."
	@mkdir -p ~/.pi/agent
	@rm -f ~/.pi/agent/AGENTS.md
	@$(MAKE) sync-agents-md

# Install Claude Code configuration
# CLAUDE.md is a symlink to the canonical ~/.pi/agent/AGENTS.md.
sync-claude: sync-agents-md require-jq
	@echo "Installing Claude Code configuration..."
	@set -e; \
	mkdir -p ~/.claude; \
	tmp_settings="$$(mktemp /tmp/claude-settings.XXXXXX)"; \
	trap 'rm -f "$$tmp_settings"' EXIT; \
	$(call build_settings,$$tmp_settings); \
	$(call assert_no_conflict,$${HOME}/.claude/settings.json,$$tmp_settings,sync-claude-force); \
	$(call ensure_safe_symlink,$${HOME}/.claude/CLAUDE.md,$${HOME}/.pi/agent/AGENTS.md,sync-claude-force); \
	$(call ensure_safe_symlink,$${HOME}/.claude/agents,$(REPO_ROOT)/claude/.claude/agents,sync-claude-force); \
	mv "$$tmp_settings" "$${HOME}/.claude/settings.json"; \
	ln -snf "$${HOME}/.pi/agent/AGENTS.md" "$${HOME}/.claude/CLAUDE.md"; \
	ln -snf "$(REPO_ROOT)/claude/.claude/agents" "$${HOME}/.claude/agents"
	@echo "Claude Code configuration installed"

sync-claude-force:
	@echo "Installing Claude Code configuration (force)..."
	@mkdir -p ~/.claude
	@rm -rf ~/.claude/agents
	@rm -f ~/.claude/CLAUDE.md ~/.claude/settings.json
	@$(MAKE) sync-claude

# Install ccstatusline configuration
sync-ccstatusline: require-stow
	@echo "Installing ccstatusline configuration..."
	@mkdir -p ~/.config/ccstatusline
	@if [ -f ~/.config/ccstatusline/settings.json ] && [ ! -L ~/.config/ccstatusline/settings.json ]; then \
		backup_file="$$HOME/.config/ccstatusline/settings.json.bak.$$(date +%Y%m%d%H%M%S)"; \
		echo "  Backing up existing settings.json → $$backup_file"; \
		mv ~/.config/ccstatusline/settings.json "$$backup_file"; \
	fi
	stow -t ~ ccstatusline
	@echo "ccstatusline configuration installed"

# Install pi configuration (owns canonical AGENTS.md; packages injected into settings.json)
sync-pi: sync-agents-md require-jq
	@echo "Installing pi configuration..."
	@mkdir -p ~/.pi/agent
	@bash "$(REPO_ROOT)/scripts/sync-pi-packages.sh" "$${HOME}/.pi/agent/settings.json" "$(REPO_ROOT)/pi/packages.json"
	@echo "pi configuration installed"
	@echo "  ~/.pi/agent/AGENTS.md (canonical instructions)"
	@echo "  ~/.pi/agent/settings.json (packages injected)"

sync-pi-force:
	@echo "Installing pi configuration (force)..."
	@mkdir -p ~/.pi/agent
	@rm -f ~/.pi/agent/AGENTS.md
	@$(MAKE) sync-pi

# Remove all symlinks and generated files (with confirmation)
clean:
	@echo "WARNING: This will remove all agent-config configurations!"
	@echo "  - ~/.claude/ (CLAUDE.md, settings.json, agents)"
	@echo "  - ~/.pi/agent/AGENTS.md (canonical instructions)"
	@echo ""
	@echo "Skills are left alone; manage them with apm or pi. See docs/ai.md."
	@echo ""
	@read -p "Are you sure? [y/N] " -n 1 -r; \
	echo ""; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		$(MAKE) clean-force; \
	else \
		echo "Clean cancelled"; \
	fi

# Force clean without confirmation (used by clean target)
clean-force:
	@echo "Removing all configurations..."
	@$(MAKE) clean-claude
	@$(MAKE) clean-pi
	@echo "All configurations removed"

clean-claude: require-jq
	@echo "Removing Claude Code configuration..."
	@set -e; \
	mkdir -p ~/.claude; \
	tmp_settings="$$(mktemp /tmp/claude-settings.XXXXXX)"; \
	trap 'rm -f "$$tmp_settings"' EXIT; \
	$(call build_settings,$$tmp_settings); \
	$(call remove_managed_file,$${HOME}/.claude/settings.json,$$tmp_settings)
	@$(call remove_managed_path,$${HOME}/.claude/CLAUDE.md,$${HOME}/.pi/agent/AGENTS.md)
	@$(call remove_managed_path,$${HOME}/.claude/agents,$(REPO_ROOT)/claude/.claude/agents)
	@echo "Claude Code configuration removed"

clean-pi:
	@echo "Removing pi configuration..."
	@set -e; \
	tmp_agents="$$(mktemp /tmp/agents-md.XXXXXX)"; \
	trap 'rm -f "$$tmp_agents"' EXIT; \
	$(call build_agents_md,$$tmp_agents); \
	$(call remove_managed_file,$${HOME}/.pi/agent/AGENTS.md,$$tmp_agents)
	@echo "  (settings.json left untouched — it is your personal file)"
	@echo "pi configuration removed"

# Check syntax of configuration files
check-syntax:
	@echo "Checking syntax..."
	@echo "Checking JSON files..."
	@for file in claude/claude_settings.json.template pi/packages.json ccstatusline/.config/ccstatusline/settings.json; do \
		if [ -f "$$file" ]; then \
			echo "  Checking $$file"; \
			python3 -m json.tool "$$file" >/dev/null || { echo "Error: Invalid JSON in $$file"; exit 1; }; \
		fi; \
	done
	@echo "Checking YAML files..."
	@if command -v yq >/dev/null 2>&1; then \
		for file in $(SKILLS_MANIFEST); do \
			echo "  Checking $$file"; \
			yq '.' "$$file" >/dev/null || { echo "Error: Invalid YAML in $$file"; exit 1; }; \
		done; \
	else \
		echo "  Warning: yq not found, skipping YAML checks"; \
	fi
	@echo "Syntax check passed"

.PHONY: all require-stow require-jq clean clean-force clean-claude clean-pi sync sync-agents-md sync-agents-md-force sync-claude sync-claude-force sync-ccstatusline sync-pi sync-pi-force check-syntax
