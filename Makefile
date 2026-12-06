# Default target
all: sync

REPO_ROOT := $(abspath $(CURDIR))

require-jq:
	@command -v jq >/dev/null 2>&1 || { echo "Error: jq is not installed. Please install it first."; exit 1; }

# Show setup commands without changing local files.
sync:
	@echo "  make sync-pi  - Sync pi package declarations"

sync-pi: require-jq
	@mkdir -p ~/.pi/agent
	@bash "$(REPO_ROOT)/scripts/sync-pi-packages.sh" "$${HOME}/.pi/agent/settings.json" "$(REPO_ROOT)/pi/packages.json"

# Check the same package manifest shape accepted by sync-pi.
check-syntax: require-jq
	@echo "Checking pi/packages.json..."
	@bash "$(REPO_ROOT)/scripts/sync-pi-packages.sh" --check "$(REPO_ROOT)/pi/packages.json"
	@echo "Syntax check passed"

.PHONY: all require-jq sync sync-pi check-syntax
