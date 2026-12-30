#!/usr/bin/env bash
# Usage: scripts/hosts-check.sh <plugin-dir>. What each host's own checker says of one plugin.
# A host that is not installed is named and skipped. Nothing outside a temporary home is written.
set -euo pipefail
dir=$(cd "$1" && pwd)
name=$(node -p 'JSON.parse(require("fs").readFileSync(process.argv[1])).name' "$dir/.claude-plugin/plugin.json")
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

if command -v claude >/dev/null; then
  CLAUDE_CONFIG_DIR="$tmp/claude" claude plugin validate --strict "$dir"
else echo "skipped: claude is not installed"; fi

if command -v muse >/dev/null; then
  export MUSE_NO_AUTO_UPDATE=1
  HOME="$tmp" muse plugins validate "$dir" --json >"$tmp/muse.json"
  node -e '
    const d = JSON.parse(require("fs").readFileSync(process.argv[1]));
    const errors = d.diagnostics.filter((x) => x.severity === "error");
    for (const x of d.diagnostics) console.log(`muse ${x.severity} ${x.code}: ${x.message}`);
    if (!d.valid || errors.length) process.exit(1);' "$tmp/muse.json"
else echo "skipped: muse is not installed"; fi

if command -v codex >/dev/null; then
  export CODEX_HOME="$tmp/codex"
  mkdir -p "$CODEX_HOME" "$tmp/market/.claude-plugin" "$tmp/market/plugins"
  cp -R "$dir" "$tmp/market/plugins/$name"
  printf '{"name":"local-check","owner":{"name":"ci"},"plugins":[{"name":"%s","source":"./plugins/%s","description":"ci"}]}' \
    "$name" "$name" >"$tmp/market/.claude-plugin/marketplace.json"
  codex plugin marketplace add "$tmp/market"
  codex plugin add "$name@local-check"
  codex plugin list --marketplace local-check --json >"$tmp/codex.json"
  node -e '
    const d = JSON.parse(require("fs").readFileSync(process.argv[1]));
    if (!d.installed.some((p) => p.name === process.argv[2] && p.installed)) process.exit(1);' "$tmp/codex.json" "$name"
else echo "skipped: codex is not installed"; fi
echo "ok: $name"
