# RealEarth: top-level Makefile
# Run `make` or `make help` for targets.

# Recipes use bash ([[ ]], echo -n); /bin/sh is dash on Debian/Ubuntu.
# Resolve bash through PATH: hosts that install it elsewhere (Homebrew, Nix,
# Alpine's /usr/bin/bash) have no /bin/bash and make would fail to start.
SHELL := $(shell command -v bash || echo /bin/bash)

.DEFAULT_GOAL := help
.PHONY: help help-all \
	setup tools-sync \
	test test-one test-fast test-height test-python test-mp coverage \
	build build-mod dll \
	install install-baked install-streamed install-height install-height-500 \
	install-height-pack-everest \
	height-test height-map height-map-500 height-map-trench height-map-install height-map-500-install \
	engine-audit dedicated-height-test \
	demo bake bake-height package sbom \
	artifacts-backup artifacts-restore artifacts-status \
	viewer viewer-build serve viewer-lint viewer-smoke \
	webmod webmod-export webmod-lint html-lint \
	lint-shell lint-yaml info check clean clean-build \

# ---------------------------------------------------------------------------
# Paths / knobs (override on the command line: make install GAME_DIR=...)
# ---------------------------------------------------------------------------
ROOT          := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
TOOLS         := $(ROOT)/tools
SCRIPTS       := $(ROOT)/scripts
SOURCE        := $(ROOT)/Source/RealEarth
CSPROJ        := $(SOURCE)/RealEarth.csproj
DLL_OUT       := $(SOURCE)/bin/Release/RealEarth.dll

# SEVENDTD_GAME_DIR is what every script reads; GAME_DIR is the make knob for
# it. Seed one from the other so an exported SEVENDTD_GAME_DIR survives make
# (an explicit GAME_DIR on the command line still wins over both).
SEVENDTD_GAME_DIR ?= $(HOME)/.local/share/Steam/steamapps/common/7 Days To Die
GAME_DIR      ?= $(SEVENDTD_GAME_DIR)
export SEVENDTD_GAME_DIR := $(GAME_DIR)

# Prefer a local SDK if present (cache or ~/.dotnet); fall back to host dotnet.
DOTNET_ROOT   ?= $(firstword \
	$(wildcard $(HOME)/.cache/dotnet-sdk) \
	$(wildcard $(HOME)/.dotnet) \
	)
ifneq ($(DOTNET_ROOT),)
  export DOTNET_ROOT
  export PATH := $(DOTNET_ROOT):$(PATH)
endif

MAP_MODE      ?= Streamed
export MAP_MODE
WORLD_SIZE    ?= 2048
# `make bake` bakes the demo pack; its own default matches the CLI default
# (bake-world --size), separate from the height-test pack size above.
BAKE_SIZE     ?= 4096
PACK_DEMO     := $(ROOT)/data/samples/demo_region
PACK_HEIGHT   := $(ROOT)/data/samples/height_test

# Local Terrarium source-tile cache. Every fetched DEM tile is persisted here,
# so packs and worlds stay rebuildable offline if the remote AWS dataset
# changes or disappears. Include it in artifact backups (docs/BACKUP_RESTORE.md).
RE_TERRARIUM_CACHE ?= $(ROOT)/data/cache/terrarium
export RE_TERRARIUM_CACHE

# WebMod (stock dashboard webui) build knobs. Build output goes under
# webmod/build (inside the tracked source tree, git-ignored): a sibling
# "WebMod/" would collide with webmod/ on case-insensitive filesystems.
# package_mod.sh renames it to the game-required WebMod/ when packaging.
WEBMOD_DIR        := $(ROOT)/webmod/build
WEBMOD_PACK       ?= $(PACK_DEMO)
WEBMOD_EXPORT_NAME ?= demo

# uv-run tools CLI from tools/ (--extra dev keeps test deps on uv.lock;
# a bare --with pytest would resolve the latest pytest outside the lock).
# --locked fails every target when pyproject.toml drifts from uv.lock, so a
# dependency change needs an explicit `uv lock` review instead of any make
# invocation silently re-resolving and rewriting the lockfile.
UV            := uv
REEARTH       := cd $(TOOLS) && $(UV) run --locked python -m realearth.cli
PYTEST        := cd $(TOOLS) && $(UV) run --locked --extra dev python -m pytest
# Python gate: ruff (lint and format), ty (types). scripts/ holds the
# standalone helpers CI also runs. ruff covers realearth, tests and
# ../scripts; the TY recipes keep the same two scopes (realearth and ../scripts
# files) so every invocation checks the same modules.
PY_SOURCES    := realearth tests ../scripts
RUFF          := cd $(TOOLS) && $(UV) run --locked --extra dev ruff check $(PY_SOURCES)
# --config pins discovery: ../scripts has no pyproject.toml above it, so ruff
# would format it with the default settings.
FORMAT        := cd $(TOOLS) && $(UV) run --locked --extra dev ruff format --check --config pyproject.toml $(PY_SOURCES)
# uv check covers only the project directory, so ../scripts needs its own run
# of the same locked ty.
TY            := cd $(TOOLS) && $(UV) check --locked --preview-features check-command --extra dev && $(UV) run --locked --extra dev ty check ../scripts

# GitHub YAML the yamllint gate covers. Keep in step with what CI lints.
YAML          := .github/dependabot.yml .github/workflows/ci.yml .github/workflows/release.yml

# Test file lists, named once. FAST_TESTS is the CI gate and the coverage
# source: a file added to one but not the other would be tested but not
# measured, or measured but never run.
MP_TESTS      := tests/test_multiplayer.py tests/test_host_fold.py tests/test_local_window.py \
	tests/test_mp_runtime_structure.py
FAST_TESTS    := tests/test_coords.py tests/test_tile_roundtrip.py \
	tests/test_height_mod_case.py tests/test_height_10k.py \
	tests/test_region.py tests/test_viewer_export.py \
	tests/test_proton_paths.py tests/test_elevation_terrarium.py \
	$(MP_TESTS) tests/test_package_zip.py tests/test_atomic_install.py
HEIGHT_TESTS  := tests/test_height_mod_case.py tests/test_height_10k.py \
	tests/test_height_test_map.py tests/test_engine_constants.py \
	tests/test_engine_expand_rules.py $(MP_TESTS)

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
help:
	@echo "RealEarth: common targets"
	@echo ""
	@echo "  Setup"
	@echo "    make setup              Sync Python tools (uv) + check game dir"
	@echo ""
	@echo "  Build / install (Steam Proton client)"
	@echo "    make build              Build RealEarth.dll"
	@echo "    make install            Build + install mod+worlds (hot-patches YDim expand at boot; MAP_MODE=$(MAP_MODE))"
	@echo "    make install-baked      Same with MAP_MODE=Baked"
	@echo "    make install-streamed   Same with MAP_MODE=Streamed (needs the tile pack: make demo first)"
	@echo "    make install-height     Height-test map + install (Everest DEM)"
	@echo "    make install-height-500 Staged 500-block peak map + install (fast test)"
	@echo "    make package            dist/RealEarth folder + deterministic zip (release artifact; needs make demo first)"
	@echo ""
	@echo "  Height mod"
	@echo "    make height-test        Offline height-mod smoke (Everest + fly room)"
	@echo "    make height-map         Generate Everest height-test pack + baked world"
	@echo "    make height-map-500     Generate staged peak gameY=500 pack + world"
	@echo "    make height-map-trench   Generate staged below-sea trench pack + world (product anchor)"
	@echo "    make height-map-install Generate Everest + install for Proton New Game"
	@echo "    make engine-audit       Print Assembly-CSharp YDim / cMaxHeight"
	@echo ""
	@echo "  Data / worlds"
	@echo "    make demo               Synthetic demo region pack"
	@echo "    make bake               Bake GeneratedWorld from demo pack"
	@echo "    make bake-height        Bake RealEarth_HeightTest only"
	@echo "    make sbom               SPDX dependency inventory → dist/"
	@echo "    make artifacts-backup   Verified archive of worlds/packs/cache (docs/BACKUP_RESTORE.md)"
	@echo "    make artifacts-restore ARCHIVE=path.tar.gz   Restore artifact archive"
	@echo "    make artifacts-status   Newest archive age + checksum check"
	@echo "    make artifacts-drill    Prove backup/restore roundtrip in a sandbox"
	@echo ""
	@echo "  Tests"
	@echo "    make test               Full Python test suite"
	@echo "    make test-one T=tests/test_coords.py::test_wrap_x      One file, node, or -k expr"
	@echo "    make test-height        Height mod + height-test map tests only"
	@echo "    make test-fast          Quick subset (coords, height, tiles)"
	@echo "    Single test: cd tools && uv run --locked --extra dev pytest tests/test_coords.py -k name"
	@echo "    make lint               ruff (lint, format) + uv check over tools/ and scripts/"
	@echo "    make lint-shell         ShellCheck over scripts/*.sh (CI gate)"
	@echo "    make lint-yaml          yamllint over the GitHub workflows (CI gate)"
	@echo ""
	@echo "  CI parity (make check runs every step of .github/workflows/ci.yml tools job)"
	@echo "    make lint-shell         shellcheck over scripts/*.sh"
	@echo "    make lint-yaml          yamllint over the GitHub workflows"
	@echo "    make artifacts-drill    backup/restore roundtrip on a sandbox tree"
	@echo "    make test               full pytest suite (CI runs it, not test-fast)"
	@echo "    make lint               ruff + uv check (CI: make -C tools lint)"
	@echo "    make viewer-lint webmod-lint html-lint   type check/lint/vnu gates"
	@echo ""
	@echo "  Viewer"
	@echo "    make viewer             Export demo pack into viewer/data/demo"
	@echo "    make viewer-build       Compile viewer/src TS into viewer/js ES modules"
	@echo "    make serve              Serve web map viewer (port 8765)"
	@echo "    make viewer-lint        strict bun check + bun lint (anti-slop + strict)"
	@echo "    make viewer-smoke       Headless chromium smoke (pack/rte/render/input)"
	@echo ""
	@echo "  WebMod (dashboard webui)"
	@echo "    make webmod-export      Export demo pack into webmod/build/data/demo"
	@echo "    make webmod             Build webmod/build/bundle.js + styling.css"
	@echo "    make webmod-lint        strict bun check + bun lint (anti-slop + strict)"
	@echo "    make html-lint          W3C vnu validation of viewer HTML + CSS"
	@echo ""
	@echo "  Misc"
	@echo "    make info               Paths + tool versions"
	@echo "    make check              Full CI-parity gate: every step of ci.yml tools job, plus the mod build"
	@echo "                           (NO_GAME_BUILD=1 drops the mod build; no game install needed)"
	@echo "    make clean              Remove Python caches / build artifacts"
	@echo ""
	@echo "Overrides: GAME_DIR=... MAP_MODE=Baked|Streamed WORLD_SIZE=2048 BAKE_SIZE=4096 DOTNET_ROOT=..."
	@echo "Also:      make -C tools help"

help-all: help
	@$(MAKE) -C $(TOOLS) help

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------
setup: tools-sync
	@test -d "$(GAME_DIR)/7DaysToDie_Data/Managed" \
		&& echo "OK game: $(GAME_DIR)" \
		|| echo "WARN: game Managed/ not found at $(GAME_DIR)"
	@command -v dotnet >/dev/null && dotnet --list-sdks | head -3 || echo "WARN: dotnet not on PATH (set DOTNET_ROOT=...)"
	@echo "OK tools ready"

tools-sync:
	@command -v $(UV) >/dev/null || { \
		echo "ERROR: uv not found on PATH. Install it (https://github.com/astral-sh/uv)" >&2; \
		echo "       e.g.: curl -LsSf https://astral.sh/uv/install.sh | sh" >&2; \
		exit 1; }
	@cd $(TOOLS) && $(UV) sync --locked --extra dev
	@echo "OK uv sync (tools/)"

# ---------------------------------------------------------------------------
# Build / install
# ---------------------------------------------------------------------------
build build-mod dll:
	@test -f "$(CSPROJ)"
	@command -v dotnet >/dev/null || { echo "ERROR: dotnet not on PATH (set DOTNET_ROOT=...)" >&2; exit 1; }
	@dotnet --version >/dev/null 2>&1 \
		|| { echo "ERROR: no .NET SDK found (dotnet host present but SDK missing). Set DOTNET_ROOT to an SDK dir (see global.json for the pinned version)." >&2; exit 1; }
	@echo "Building $(CSPROJ) → Release"
	dotnet build "$(CSPROJ)" -c Release -p:GameDir="$(GAME_DIR)"
	@test -f "$(DLL_OUT)" && ls -la "$(DLL_OUT)"

install: build
	@echo "Installing (MAP_MODE=$(MAP_MODE)) → $(GAME_DIR)"
	MAP_MODE="$(MAP_MODE)" "$(SCRIPTS)/install_proton.sh"

install-baked:
	@$(MAKE) install MAP_MODE=Baked

install-streamed:
	@$(MAKE) install MAP_MODE=Streamed

install-height: height-map-install

# The dashboard webui serves its map packs from WebMod/data/<pack>; ship the
# export with the bundle whenever a pack exists to export. A Baked package with
# no pack (packaging allows that) still builds, just without the webui data.
PACK_DEP     := $(shell test -d $(PACK_DEMO) && echo webmod-export)

package: build webmod sbom $(PACK_DEP)
	@GAME_DIR="$(GAME_DIR)" "$(SCRIPTS)/package_mod.sh" "$(ROOT)/dist/RealEarth"
	@"$(SCRIPTS)/package_zip.sh" "$(ROOT)/dist/RealEarth"
	@echo "OK package → $(ROOT)/dist/RealEarth (+ RealEarth-v*.zip, sha256 + buildinfo sidecars, dist/realearth-deps.spdx.json; includes WebMod webui)"

# SPDX 2.3 dependency inventory from the committed lock/pin files
# (uv.lock, packages.lock.json, toolchain-versions.env). Written beside the
# packaged mod so every release carries a machine-readable dependency list.
sbom:
	@mkdir -p "$(ROOT)/dist"
	@cd $(TOOLS) && $(UV) run --locked python ../scripts/sbom.py "$(ROOT)/dist/realearth-deps.spdx.json"

# ---------------------------------------------------------------------------
# Height mod
# ---------------------------------------------------------------------------
height-test:
	@$(REEARTH) height-mod-test

height-map:
	@$(REEARTH) height-test-map --repo "$(ROOT)" --size $(WORLD_SIZE) \
		--source terrarium --terrarium-zoom 12

height-map-500:
	@$(REEARTH) height-test-map --repo "$(ROOT)" --size $(WORLD_SIZE) \
		--peak-game-y 500 --pack-size 512

height-map-trench:
	@$(REEARTH) height-test-map --repo "$(ROOT)" --size $(WORLD_SIZE) \
		--trench-game-y 5000 --pack-size 512

height-map-install:
	@$(REEARTH) height-test-map --repo "$(ROOT)" --size $(WORLD_SIZE) \
		--source terrarium --terrarium-zoom 12 --install

height-map-500-install:
	@$(REEARTH) height-test-map --repo "$(ROOT)" --size $(WORLD_SIZE) \
		--peak-game-y 500 --pack-size 512 --install

install-height-500: build height-map-500-install
	@chmod +x "$(SCRIPTS)/install_height_pack.sh"
	@"$(SCRIPTS)/install_height_pack.sh" h500
	@echo "OK RealEarth_H500. New Game -> RealEarth_H500 (peak gameY=500)"

install-height-pack-everest: build
	@chmod +x "$(SCRIPTS)/install_height_pack.sh"
	@"$(SCRIPTS)/install_height_pack.sh" everest

engine-audit:
	@$(REEARTH) engine-audit

# Headless dedicated load test (Everest-scale YDim). Does not pause when empty.
# Installs SharedFixed multiplayer config from Config/realearth.mp.json.
# ServerMaxPlayerCount defaults to 1024 (RE_SERVER_MAX_PLAYERS overrides).
dedicated-height-test:
	@chmod +x "$(SCRIPTS)/run_dedicated_height_test.sh"
	@"$(SCRIPTS)/run_dedicated_height_test.sh"

# Unit multiplayer model + C# structure (LiteNet load bots live in sibling 7dtd-loadgen)
test-mp:
	@$(PYTEST) $(MP_TESTS) -q --tb=short

# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------
demo:
	@$(REEARTH) demo --out "$(PACK_DEMO)"
	@echo "OK demo pack → $(PACK_DEMO)"

bake:
	@$(REEARTH) bake-world --pack "$(PACK_DEMO)" --out "$(ROOT)/worlds/RealEarth" \
		--size $(BAKE_SIZE) --name RealEarth --generated
	@echo "OK world → $(ROOT)/worlds/RealEarth"

bake-height: height-map

# Durability net for git-ignored generated state (worlds/, packs, tile cache,
# viewer data). Archives are checksum-verified on write; restore refuses to
# clobber without RE_FORCE_RESTORE=1. See docs/BACKUP_RESTORE.md.
artifacts-backup:
	@chmod +x "$(SCRIPTS)/backup_artifacts.sh"
	@"$(SCRIPTS)/backup_artifacts.sh" backup

artifacts-restore:
	@test -n "$(ARCHIVE)" || { echo "ERROR: pass ARCHIVE=path/to/realearth-artifacts-*.tar.gz" >&2; exit 1; }
	@chmod +x "$(SCRIPTS)/backup_artifacts.sh"
	@"$(SCRIPTS)/backup_artifacts.sh" restore "$(ARCHIVE)"

# Freshness and integrity of the newest archive. Exits nonzero when no archive
# exists, the newest is older than RE_BACKUP_MAX_AGE_DAYS, or its checksum no
# longer matches. Nothing schedules a backup, so run this to find out.
artifacts-status:
	@chmod +x "$(SCRIPTS)/backup_artifacts.sh"
	@"$(SCRIPTS)/backup_artifacts.sh" status

# Prove the backup/restore roundtrip on synthetic state inside a temp
# sandbox (clobber guard, forced-restore move-aside, corrupt-archive
# refusal). Run this after any change to backup_artifacts.sh; CI does.
artifacts-drill:
	@chmod +x "$(SCRIPTS)/backup_artifacts.sh" "$(SCRIPTS)/artifacts_drill.sh"
	@"$(SCRIPTS)/artifacts_drill.sh"

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------
test test-python:
	@$(PYTEST) -q --tb=short

# One file, one node, or a -k expression:
#   make test-one T=tests/test_coords.py
#   make test-one T=tests/test_coords.py::test_wrap_x
#   make test-one T="-k wrap"
test-one:
	@test -n "$(T)" || { echo "ERROR: pass T=<tests/file.py[::node] | -k expr>" >&2; exit 1; }
	@$(PYTEST) $(T) -q --tb=short

lint lint-python:
	@$(RUFF)
	@$(FORMAT)
	@$(TY)

# ShellCheck gate over scripts/*.sh. CI runs this on every push; run it
# before committing script edits so failures do not surface only after push.
lint-shell:
	@command -v shellcheck >/dev/null || { echo "ERROR: shellcheck not found (apt/brew install shellcheck; CI requires it)" >&2; exit 1; }
	@shellcheck "$(SCRIPTS)"/*.sh
	@echo "OK shellcheck ($(SCRIPTS)/*.sh)"

# yamllint gate over the GitHub YAML (.yamllint holds the config, its header
# the reason for each deviation from the default preset). Both workflows run
# it, so a pipeline file is linted by the same commit that changes it.
lint-yaml:
	@command -v yamllint >/dev/null || { echo "ERROR: yamllint not found (apt/brew install yamllint; CI requires it)" >&2; exit 1; }
	@yamllint $(YAML)
	@echo "OK yamllint ($(YAML))"

test-height:
	@$(PYTEST) $(HEIGHT_TESTS) -q --tb=short
	@$(REEARTH) height-mod-test

test-fast:
	@$(PYTEST) $(FAST_TESTS) -q --tb=line

# Line coverage of the realearth package under the same fast pytest list
# test-fast runs. Writes tools/.coverage; CI renders it into the README
# badge with scripts/coverage_badge.py.
COV := $(UV) run --locked --extra dev python -m coverage

coverage:
	rm -f $(TOOLS)/.coverage $(TOOLS)/.coverage.*
	cd $(TOOLS) && $(COV) run --append --source=realearth -m pytest $(FAST_TESTS) -q --tb=line
	cd $(TOOLS) && $(COV) report -m

# Mirrors ci.yml (tools job) step for step, as far as a game-less machine
# allows: build needs the installed game assemblies. demo + viewer export the
# pack the viewer smoke loads, so a clean clone reaches viewer-smoke instead of
# stopping at its missing-prerequisite error. It runs the full pytest suite,
# not test-fast, because CI runs the full suite: a test file outside FAST_TESTS
# would otherwise pass here and fail only after push. test-fast stays the edit
# loop; this is the pre-push gate. NO_GAME_BUILD=1 drops the one step CI cannot
# run, so a machine without the game install still gets the whole gate instead
# of a build failure at the end of a long run.
CHECK_BUILD   := $(if $(filter 1,$(NO_GAME_BUILD)),,build)
check: setup lint-shell lint-yaml artifacts-drill test lint-python \
	demo viewer $(CHECK_BUILD) viewer-build viewer-lint viewer-smoke webmod-lint html-lint
	@echo "OK check: the ci.yml tools job, step for step$(if $(CHECK_BUILD), + the mod build,)"

# ---------------------------------------------------------------------------
# Viewer
# ---------------------------------------------------------------------------
viewer:
	@$(REEARTH) export-viewer --pack "$(PACK_DEMO)" --out "$(ROOT)/viewer/data/demo"
	@echo "OK viewer data → $(ROOT)/viewer/data/demo"

viewer-build:
	bash scripts/build-viewer.sh
	bash scripts/vendor-three.sh --check

viewer-lint:
	bash scripts/lint-viewer.sh

viewer-smoke:
	bash scripts/test-viewer-smoke.sh

serve: viewer-build
	@$(REEARTH) serve --port 8765

# ---------------------------------------------------------------------------
# WebMod (stock dashboard webui)
# ---------------------------------------------------------------------------
webmod:
	bash scripts/build-webmod.sh

webmod-export:
	@$(REEARTH) export-viewer --pack "$(WEBMOD_PACK)" --out "$(WEBMOD_DIR)/data/$(WEBMOD_EXPORT_NAME)"
	@echo "OK webmod data → $(WEBMOD_DIR)/data/$(WEBMOD_EXPORT_NAME)"

webmod-lint:
	bash scripts/lint-webmod.sh

html-lint:
	bash scripts/lint-html.sh

# ---------------------------------------------------------------------------
# Info / clean
# ---------------------------------------------------------------------------
info:
	@echo "ROOT       = $(ROOT)"
	@echo "GAME_DIR   = $(GAME_DIR)"
	@echo "DOTNET_ROOT= $(DOTNET_ROOT)"
	@echo "MAP_MODE   = $(MAP_MODE)"
	@echo "DLL_OUT    = $(DLL_OUT)"
	@echo "PACK_DEMO  = $(PACK_DEMO)"
	@echo "PACK_HEIGHT= $(PACK_HEIGHT)"
	@command -v dotnet >/dev/null && echo -n "dotnet     = " && dotnet --version || echo "dotnet     = (missing)"
	@command -v uv >/dev/null && echo -n "uv         = " && uv --version || echo "uv         = (missing)"
	@$(REEARTH) info 2>/dev/null || true

clean: clean-build
	@find $(TOOLS) -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	@find $(TOOLS) -type d -name .pytest_cache -exec rm -rf {} + 2>/dev/null || true
	@rm -rf $(TOOLS)/.ruff_cache 2>/dev/null || true
	@echo "OK cleaned Python caches"

clean-build:
	@rm -rf $(SOURCE)/bin $(SOURCE)/obj
	@echo "OK cleaned C# bin/obj"
