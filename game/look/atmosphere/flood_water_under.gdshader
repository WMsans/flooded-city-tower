// Game-local unshaded underwater flood surface shader swapped in by FloodUnderwater when submerged.
// Declares Flood's CDLOD instance uniforms cleanly so pooled patches never warn while underwater.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, unshaded;

instance uniform float patch_size = 64.0;
instance uniform float patch_grid_res = 48.0;
instance uniform float min_lod_morph_distance = 128.0;
instance uniform float max_lod_morph_distance = 160.0;

#define WATER_UNSHADED
#include "res://addons/dk_voxel/water/voxel_water.gdshaderinc"
