#!/usr/bin/env bash
# build.sh — compile every GDExtension in the project into its addon's bin/ dir.
#   ./build.sh            template_debug libraries (the ones the editor loads)
#   ./build.sh --release  also template_release
#   ./build.sh --test     also build & run dk_voxel's core self-test (no Godot needed)
#   ./build.sh -j N       job count (default: nproc)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$ROOT/addons/dk_voxel/build.sh" "$@"
