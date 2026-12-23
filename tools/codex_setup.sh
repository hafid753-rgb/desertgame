#!/usr/bin/env bash
# Codex / CI setup: install the private AGLS Godot export into
# game/art/third_party/agls (gitignored). Needs read access to the private
# repo hafid753-rgb/agls (grant it to the Codex GitHub app). Fetches only its
# godot/ folder from branch godot-export, plain git (about 410 MB), no LFS,
# and no Unreal project.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# the owner's zip of 2026-12-23 holds newer data than the branch (docs/AGENT_HANDOFF.md)
if [ -d "$ROOT/game/art/third_party/agls/mm_zombie" ] && [ "${1:-}" != "--force" ]; then
  echo "game/art/third_party/agls already holds newer data than the branch: nothing done. --force installs the branch over it."
  exit 0
fi
TMP="$(mktemp -d)"
GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 --branch godot-export --filter=blob:none --sparse \
  "${AGLS_URL:-https://github.com/hafid753-rgb/agls.git}" "$TMP/agls"
git -C "$TMP/agls" sparse-checkout set godot
rm -rf "$ROOT/game/art/third_party/agls"
cp -r "$TMP/agls/godot/agls" "$ROOT/game/art/third_party/agls"
gunzip -f "$ROOT/game/art/third_party/agls/agls_mm.glb.gz"
rm -rf "$TMP"
# import once so the scenes can load the GLBs (needs godot on PATH)
if command -v godot >/dev/null; then godot --headless --path "$ROOT" --import >/dev/null 2>&1 || true; fi
echo "AGLS Godot export installed: $(du -sh "$ROOT/game/art/third_party/agls" | cut -f1)"
