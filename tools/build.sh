#!/usr/bin/env bash
# build.sh — compile every GDExtension in the project into its addon's bin/ dir.
#   ./build.sh            template_debug libraries (the ones the editor loads)
#   ./build.sh --release  also template_release
#   ./build.sh --test     also build & run dk_voxel's core self-test (no Godot needed)
#   ./build.sh -j N       job count (default: nproc)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DK_ARGS=(); TK_ARGS=()
while [ $# -gt 0 ]; do
	case "$1" in
		--test) DK_ARGS+=(--test) ;;  # native/ has no self-test
		--release) DK_ARGS+=(--release); TK_ARGS+=(--release) ;;
		-j) DK_ARGS+=(-j "$2"); TK_ARGS+=(-j "$2"); shift ;;
		-j*) DK_ARGS+=("$1"); TK_ARGS+=("$1") ;;
		*) echo "build.sh: unknown argument: $1" >&2; exit 2 ;;
	esac
	shift
done
# The +... guard keeps `set -u` happy on macOS's bash 3.2 when an array is empty.
"$ROOT/addons/dk_voxel/build.sh" ${DK_ARGS[@]+"${DK_ARGS[@]}"}
"$ROOT/native/build.sh" ${TK_ARGS[@]+"${TK_ARGS[@]}"}
