#!/usr/bin/env bash
# Converts the terrain texture packs into the layout the material set samples:
# game/materials/textures/<name>/<name>_<map>.png, TEXTURE_ARRAY_SIZE (1024) RGBA8.
# Same settings as addons/dk_voxel/tools/organize_material.sh (PNG32, sRGB tag, stripped): albedo, normal,
# roughness, ao and height. Normal/roughness/ao/height are data and are copied through, not tinted.
# The packs' metallic and extra normal maps are skipped: VoxelMaterialDef has a scalar metallic, and Godot
# wants the OpenGL normal (the zip's _normalogl).
#
#   tools/make_textures.sh [VOL2_DIR] [BRICKS_ZIP]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/game/materials/textures"
SIZE=1024 # must match TEXTURE_ARRAY_SIZE in addons/dk_voxel/src/core/voxel_materials.cpp
VOL2="${1:-$HOME/Development/Unity/RayTraceVoxel/Assets/Textures/terrain_textures_vol2}"
ZIP="${2:-$HOME/Pictures/slops/Materials_BricksAndWalls.zip}"
MAGICK="$(command -v magick || command -v convert)" || { echo "make_textures.sh: ImageMagick not found" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# $1 source image, $2 material name, $3 map: resized to the array size, RGBA, sRGB.
put() {
	mkdir -p "$OUT/$2"
	"$MAGICK" "$1" -resize "${SIZE}x${SIZE}!" -alpha set -colorspace sRGB -strip PNG32:"$OUT/$2/$2_$3.png"
	[ "$("$MAGICK" identify -format '%wx%h' "$OUT/$2/$2_$3.png")" = "${SIZE}x${SIZE}" ] || { echo "resize failed: $OUT/$2/$2_$3.png" >&2; exit 1; }
}

# terrain_textures_vol2: T_<set>_<kind>.tga, uncompressed 2048.
for dir in "$VOL2"/*/; do
	name="$(basename "${dir%/}")"
	for pair in basecolor:albedo normal:normal roughness:roughness ambientOcclusion:ao height:height; do
		src="$dir/T_${name}_${pair%%:*}.tga"
		[ -f "$src" ] || { echo "missing $src" >&2; exit 1; }
		put "$src" "$name" "${pair##*:}"
	done
	echo "vol2: $name"
done

# Materials_BricksAndWalls: JPEG/<Set>/<Set>_<kind>.jpg, 4096; BricksWall_01 -> bricks_wall_01.
unzip -q "$ZIP" 'JPEG/*' -d "$TMP"
for dir in "$TMP"/JPEG/*/; do
	set_name="$(basename "${dir%/}")"
	name="$(printf '%s' "$set_name" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr '[:upper:]' '[:lower:]')"
	for pair in basecolor:albedo normalogl:normal roughness:roughness ambientocclusion:ao height:height; do
		src="$dir/${set_name}_${pair%%:*}.jpg"
		[ -f "$src" ] || { echo "missing $src" >&2; exit 1; }
		put "$src" "$name" "${pair##*:}"
	done
	echo "bricks: $name"
done

echo "==> $(find "$OUT" -name '*.png' | wc -l) textures, $(du -sh "$OUT" | cut -f1) in $OUT"
