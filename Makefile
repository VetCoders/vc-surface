.PHONY: all fmt build check test docs servedocs icons release release-local release-install info-certs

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

icons:
	assets/icon/update.sh

release:
	zsh -ic 'bash scripts/build-vc-terminal-release.sh'

release-local:
	zsh -ic 'bash scripts/build-vc-terminal-release.sh --no-notarize'

release-install:
	zsh -ic 'bash scripts/build-vc-terminal-release.sh --install'

info-certs:
	security find-identity -v -p codesigning | grep -E "Developer ID|Apple Development" || true

fmt:
	cargo +nightly fmt

docs:
	ci/build-docs.sh

servedocs:
	ci/build-docs.sh serve
