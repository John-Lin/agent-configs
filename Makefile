# Default target
all: sync

# Recipes use bash-only features ([[ ]], read -n).
SHELL := /bin/bash

REPO_ROOT := $(abspath $(CURDIR))

# Shared skills are installed outside make. apm/apm.yml is a tracked reference
# copy of the user-scope manifest; see docs/ai.md for the apm workflow.
SKILLS_MANIFEST := $(REPO_ROOT)/apm/apm.yml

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

require-jq:
	@command -v jq >/dev/null 2>&1 || { echo "Error: jq is not installed. Please install it first."; exit 1; }

# Show setup commands without changing local files.
sync:
	@echo "  make sync-pi  - Install pi instructions and packages"
	@echo "  See docs/ai.md for skills managed separately with apm."

# Generate pi's canonical instructions without replacing local edits.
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

# Confirm before removing generated instructions.
clean:
	@echo "Remove the managed ~/.pi/agent/AGENTS.md?"
	@echo "Pi settings and skills will be left alone."
	@read -p "Are you sure? [y/N] " -n 1 -r; \
	echo ""; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		$(MAKE) clean-force; \
	else \
		echo "Clean cancelled"; \
	fi

clean-force: clean-pi

clean-pi:
	@echo "Cleaning pi instructions..."
	@set -e; \
	tmp_agents="$$(mktemp /tmp/agents-md.XXXXXX)"; \
	trap 'rm -f "$$tmp_agents"' EXIT; \
	$(call build_agents_md,$$tmp_agents); \
	$(call remove_managed_file,$${HOME}/.pi/agent/AGENTS.md,$$tmp_agents)

# Check the same package manifest shape accepted by sync-pi.
check-syntax: require-jq
	@echo "Checking pi/packages.json..."
	@bash "$(REPO_ROOT)/scripts/sync-pi-packages.sh" --check "$(REPO_ROOT)/pi/packages.json"
	@echo "Checking apm/apm.yml..."
	@if command -v yq >/dev/null 2>&1; then \
		for file in $(SKILLS_MANIFEST); do \
			echo "  Checking $$file"; \
			yq '.' "$$file" >/dev/null || { echo "Error: Invalid YAML in $$file"; exit 1; }; \
		done; \
	else \
		echo "  Warning: yq not found, skipping YAML checks"; \
	fi
	@echo "Syntax check passed"

.PHONY: all require-jq clean clean-force clean-pi sync sync-agents-md sync-agents-md-force sync-pi sync-pi-force check-syntax
