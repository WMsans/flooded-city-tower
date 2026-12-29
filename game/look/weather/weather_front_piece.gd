class_name WeatherFrontPiece
extends Node3D
## Base class for each modular weather front; WeatherRig drives the virtual lifecycle.

const SLOT_ANGLE := deg_to_rad(26.0)

var front_id: StringName
var slot_index := 0
var slot_count := 1
var rig: Node


func setup(_ctx: WeatherContext) -> void:
	pass


func update_state(_ctx: WeatherContext) -> void:
	pass


func lighting_offset(_ctx: WeatherContext) -> WeatherLightingOffset:
	return WeatherLightingOffset.new()


func on_strike_warned(_at: Vector3) -> void:
	pass


func on_strike_resolved(_at: Vector3) -> void:
	pass


## Upwind azimuth for this slot: straight upwind alone, or ±26° when paired.
func slot_direction(upwind_dir: Vector3) -> Vector3:
	if slot_count == 2:
		return upwind_dir.rotated(Vector3.UP, -SLOT_ANGLE if slot_index == 0 else SLOT_ANGLE)
	return upwind_dir


## Push the common sky/front shader uniforms every front material reads.
func apply_sky_common(mat: ShaderMaterial, ctx: WeatherContext) -> void:
	if mat == null or ctx == null:
		return
	mat.set_shader_parameter(&"light_dir", ctx.light_dir)
	mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	mat.set_shader_parameter(&"approach", ctx.approach)
	mat.set_shader_parameter(&"squall_intensity", ctx.squall_intensity)
