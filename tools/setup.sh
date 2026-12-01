#!/usr/bin/env bash
# Makes a fresh clone playable: builds both engine libraries and imports the project. Run again after pulling.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
"$ROOT/addons/dk_voxel/build.sh" --release --test
"$ROOT/native/build.sh" --release
# An editor that finds a new extension and quits at once crashes, so the list is written before it first runs.
mkdir -p "$ROOT/.godot"
printf 'res://addons/dk_voxel/dk_voxel.gdextension\nres://addons/tk_build/tk_build.gdextension\n' > "$ROOT/.godot/extension_list.cfg"
"$GODOT" --headless --path "$ROOT" --editor --quit > /dev/null 2>&1 || true
[ -f "$ROOT/.godot/global_script_class_cache.cfg" ] || { echo "setup: the import failed; run: godot --headless --path . --editor --quit" >&2; exit 1; }
echo "==> Ready."
