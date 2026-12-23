#!/usr/bin/env bash
# Gate the webmod TypeScript sources (webmod/src):
#   1. bun check: the type gate (strict per webmod/tsconfig.json).
#   2. bun lint over the .ts sources with the anti-slop + strict rule set in
#      .oxlintrc.webmod.jsonc (warnings fail via --deny-warnings). The config
#      enables options.typeAware for the typescript/* rules that need types.
#
# The pins live in scripts/toolchain-versions.env, the single source of truth
# shared by every build/lint script; the resolved artifacts are recorded (with
# hashes) in scripts/js-toolchain.lock and installed by
# scripts/install-js-toolchain.sh. The type checker and the linter are part of
# bun, which CI pins.
#
# Requires: bun 1.5 or later, python3 (already a make check requirement).

set -euo pipefail

usage() {
  # Header comment with the leading '# ' stripped; a fixed line range would
  # shift whenever a note is added above it.
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$root/scripts/toolchain-versions.env"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/realearth/js-toolchain"
src_dir="$root/webmod/src"

# 1. Toolchain: the @rikalabs plugin and the vendored dmmulroy/anti-slop
#    plugin source (pinned by ANTI_SLOP_SHA; the project is vendored source, not
#    an npm package) come from the
#    shared cache, installed from the committed lockfile with hash
#    verification. The same cache dir also serves build-viewer.sh,
#    build-webmod.sh, lint-viewer.sh and lint-html.sh.
bash "$root/scripts/install-js-toolchain.sh" "$cache_dir" >/dev/null

# 2. Type check (strict per webmod/tsconfig.json).
bun check --no-script -p "$root/webmod/tsconfig.json"

# 3. Lint the sources with bun lint, which runs next to the installed plugins
#    because jsPlugins resolve relative to the config file's directory; a copy
#    of the config is placed there each run.
cp "$root/.oxlintrc.webmod.jsonc" "$cache_dir/oxlintrc.webmod.jsonc"
cd "$cache_dir"
bun lint --no-script --config oxlintrc.webmod.jsonc --deny-warnings "$src_dir"

echo "realearth: lint-webmod: type check and lint ok"
