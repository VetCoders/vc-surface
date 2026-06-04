.PHONY: help all fmt build check test docs servedocs

HELP_C_CYAN   := \033[36m
HELP_C_GREEN  := \033[32m
HELP_C_YELLOW := \033[33m
HELP_C_RESET  := \033[0m

all: build

test:
	cargo nextest run
	cargo nextest run -p wezterm-escape-parser # no_std by default

check:
	cargo check
	cargo check -p wezterm-escape-parser
	cargo check -p wezterm-cell
	cargo check -p wezterm-surface
	cargo check -p wezterm-ssh

build:
	cargo build $(BUILD_OPTS) -p wezterm
	cargo build $(BUILD_OPTS) -p wezterm-gui
	cargo build $(BUILD_OPTS) -p wezterm-mux-server
	cargo build $(BUILD_OPTS) -p strip-ansi-escapes

fmt:
	cargo +nightly fmt

docs:
	ci/build-docs.sh

servedocs:
	ci/build-docs.sh serve

help:
	@printf "\n$(HELP_C_CYAN)wezterm$(HELP_C_RESET) - local cargo targets\n\n"
	@printf "  $(HELP_C_YELLOW)BUILD / CHECK$(HELP_C_RESET)\n"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "all" "Alias for build"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "build" "Build wezterm binaries"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "check" "Run cargo check targets"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "test" "Run nextest targets"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "fmt" "Run cargo +nightly fmt"
	@printf "\n  $(HELP_C_YELLOW)DOCS$(HELP_C_RESET)\n"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "docs" "Build docs"
	@printf "    $(HELP_C_GREEN)%-12s$(HELP_C_RESET) %s\n" "servedocs" "Build and serve docs"
