# Default target
all: sync

REPO_ROOT := $(abspath $(CURDIR))

# Shared skills are installed outside make. apm/apm.yml is a tracked reference
# copy of the user-scope manifest; see docs/ai.md for the apm workflow.
SKILLS_MANIFEST := $(REPO_ROOT)/apm/apm.yml

require-jq:
	@command -v jq >/dev/null 2>&1 || { echo "Error: jq is not installed. Please install it first."; exit 1; }

# Show setup commands without changing local files.
sync:
	@echo "  make sync-pi  - Sync pi package declarations"
	@echo "  See docs/ai.md for skills managed separately with apm."

sync-pi: require-jq
	@mkdir -p ~/.pi/agent
	@bash "$(REPO_ROOT)/scripts/sync-pi-packages.sh" "$${HOME}/.pi/agent/settings.json" "$(REPO_ROOT)/pi/packages.json"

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

.PHONY: all require-jq sync sync-pi check-syntax
