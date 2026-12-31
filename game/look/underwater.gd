class_name FloodUnderwater
extends Node
## The look under the flood, as VoxelUnderwater's is in voxel water: water fog, the tint and wobble effect, and the
## surface's unshaded variant. Everything is put back on surfacing.

const SHADER := preload("res://game/look/atmosphere/flood_water.gdshader")
const SHADER_UNDER := preload("res://game/look/atmosphere/flood_water_under.gdshader")
const FALLBACK_NORMAL_TEX: Texture2D = preload("res://addons/dk_voxel/water/water_normal.tres")
const FOG_COLOR := Color(0.06, 0.28, 0.36)
const FOG_DENSITY := 1.0 / 16.0

@export var flood: Flood
@export var environment: Environment

@export var effect: VoxelUnderwaterEffect
@export var atmosphere_effect: AtmosphereEffect
var _under := false
var _saved := {}


func _ready() -> void:
	if effect:
		effect.enabled = false
	if atmosphere_effect:
		atmosphere_effect.enabled = true


func is_underwater() -> bool:
	return _under


func _exit_tree() -> void:
	_switch(false)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	_switch(cam != null and flood.depth_at(cam.global_position) > 0.0)
	if _under and effect:
		effect.water_level = flood.level
		effect.fog_density = FOG_DENSITY
		effect.time = fmod(Time.get_ticks_usec() * 1e-6, 3600.0)
		var ntex: Variant = flood.material.get_shader_parameter(&"water_normal_tex") if flood.material else null
		effect.normal_tex = ntex if ntex is Texture2D else FALLBACK_NORMAL_TEX


func _switch(on: bool) -> void:
	if on == _under:
		return
	_under = on
	if flood and flood.material:
		flood.material.shader = SHADER_UNDER if on else SHADER
		flood.material.set_shader_parameter(&"water_camera_in", on)
	if effect:
		effect.enabled = on
	if atmosphere_effect:
		atmosphere_effect.enabled = not on
	if not environment:
		return
	if on:
		for f in VoxelUnderwater.FOG_FIELDS:
			_saved[f] = environment.get(f)
		environment.fog_enabled = true
		environment.fog_mode = Environment.FOG_MODE_DEPTH
		environment.fog_light_color = FOG_COLOR
		environment.fog_density = 1.0
		environment.fog_sky_affect = 1.0
		environment.fog_depth_begin = 0.0
		environment.fog_depth_end = VoxelUnderwater.FOG_END / FOG_DENSITY
		environment.fog_depth_curve = VoxelUnderwater.FOG_CURVE
		environment.fog_aerial_perspective = 0.0
	else:
		for f: StringName in _saved:
			environment.set(f, _saved[f])
		environment.fog_enabled = false
