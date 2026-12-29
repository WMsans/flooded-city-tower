class_name FloodUnderwater
extends Node
## The look under the flood, as VoxelUnderwater's is in voxel water: water fog, the tint and wobble effect, and the
## surface's unshaded variant. Everything is put back on surfacing.

const SHADER := preload("res://game/look/atmosphere/flood_water.gdshader")
const SHADER_UNDER := preload("res://addons/dk_voxel/water/voxel_water_under.gdshader")
const FOG_COLOR := Color(0.06, 0.28, 0.36)
const FOG_DENSITY := 1.0 / 16.0

@export var flood: Flood
@export var environment: Environment

@export var effect: VoxelUnderwaterEffect
@export var atmosphere_effect: AtmosphereEffect
var _under := false
var _saved := {}


func is_underwater() -> bool:
	return _under


## Legacy no-op kept until Task 7 removes callers from sky.gd / weather_rig.gd / run/weather.gd.
func set_air_fog_color(_c: Color) -> void:
	pass


## Legacy no-op kept until Task 7 removes callers from sky.gd / weather_rig.gd / run/weather.gd.
func set_air_fog_density(_d: float) -> void:
	pass


## Legacy no-op kept until Task 7 removes callers from sky.gd / weather_rig.gd / run/weather.gd.
func set_air_fog_sky_affect(_v: float) -> void:
	pass


func _exit_tree() -> void:
	_switch(false)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	_switch(cam != null and flood.depth_at(cam.global_position) > 0.0)
	if _under and effect:
		effect.water_level = flood.level
		effect.fog_density = FOG_DENSITY
		effect.time = fmod(Time.get_ticks_usec() * 1e-6, 3600.0)
		effect.normal_tex = flood.material.get_shader_parameter(&"water_normal_tex")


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
