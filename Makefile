# Skyhop developer commands. Run `make help` for the list.
# Override the Godot binary with: make run GODOT=/path/to/godot

SHELL := /bin/bash
GODOT ?= $(shell command -v godot 2>/dev/null || echo /Applications/Godot.app/Contents/MacOS/Godot)
GODOT_VERSION := $(shell tr -d '[:space:]' < .godot-version)
GDSCRIPT_DIRS := src tests
BUILD_DIR := build
PORT ?= 8000
PYTHON ?= tools/.venv/bin/python
ART_GENERATORS := $(sort $(wildcard tools/art/gen_*.py))
AUDIO_GENERATORS := $(sort $(wildcard tools/audio/gen_*.py))

.DEFAULT_GOAL := help
.PHONY: help bootstrap import run edit test lint fmt check assets export-web export-linux \
	export-windows export-macos export-all dev clean

help: ## Show this help
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / \
		{printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

bootstrap: ## Install GUT, Kenney assets, gdtoolkit and export templates (idempotent)
	tools/bootstrap.sh

import: ## Headless import (rebuilds .godot/ and the global class cache)
	$(GODOT) --headless --path . --import

run: ## Play the game
	$(GODOT) --path .

edit: ## Open the project in the Godot editor
	$(GODOT) --path . --editor

test: import ## Run the GUT unit tests headless (JUnit report in build/reports/)
	@mkdir -p $(BUILD_DIR)/reports
	@set -o pipefail; $(GODOT) --headless --path . -s addons/gut/gut_cmdln.gd \
		-gconfig=res://.gutconfig.json 2>&1 | tee $(BUILD_DIR)/reports/gut.log
	@! grep -q "SCRIPT ERROR" $(BUILD_DIR)/reports/gut.log \
		|| (echo "A test script failed to compile (SCRIPT ERROR in the log)" && exit 1)

lint: ## gdlint + gdformat --check
	gdformat --check $(GDSCRIPT_DIRS)
	gdlint $(GDSCRIPT_DIRS)

fmt: ## Format all GDScript in place
	gdformat $(GDSCRIPT_DIRS)

check: lint test ## Lint and test (what CI runs)

assets: ## Regenerate all art and audio (tools/art/gen_*.py, tools/audio/gen_*.py), then import
	@set -e; for gen in $(ART_GENERATORS) $(AUDIO_GENERATORS); do \
		echo "==> $$gen"; $(PYTHON) $$gen; \
	done
	$(GODOT) --headless --path . --import

export-web: import ## Export the Web build to build/web/
	@mkdir -p $(BUILD_DIR)/web
	$(GODOT) --headless --path . --export-release "Web" $(BUILD_DIR)/web/index.html

export-linux: import ## Export the Linux build to build/linux/
	@mkdir -p $(BUILD_DIR)/linux
	$(GODOT) --headless --path . --export-release "Linux" $(BUILD_DIR)/linux/skyhop.x86_64

export-windows: import ## Export the Windows build to build/windows/
	@mkdir -p $(BUILD_DIR)/windows
	$(GODOT) --headless --path . --export-release "Windows Desktop" $(BUILD_DIR)/windows/Skyhop.exe

export-macos: import ## Export the macOS build to build/macos/
	@mkdir -p $(BUILD_DIR)/macos
	$(GODOT) --headless --path . --export-release "macOS" $(BUILD_DIR)/macos/Skyhop.zip

export-all: export-web export-linux export-windows export-macos ## Export every platform

dev: ## Live-reload web build on http://localhost:$(PORT) (tools/dev_server.py)
	python3 tools/dev_server.py --port $(PORT) --godot "$(GODOT)"

clean: ## Remove build output and the import cache
	rm -rf $(BUILD_DIR) .godot
