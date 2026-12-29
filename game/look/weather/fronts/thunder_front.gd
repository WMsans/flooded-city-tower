class_name ThunderFront
extends WeatherFrontPiece
## Thunderstorm front: towering anvil with internal sheet lightning, rain foot, local rain, and strike arcs.

const THUNDER_SHADER := preload("res://game/look/weather/shaders/thunder_anvil.gdshader")
const RAIN_CURTAIN_SHADER := preload("res://game/look/weather/shaders/rain_curtain.gdshader")

const SLOT_RADIUS := 2500.0
const OVERHEAD_RADIUS := 700.0
const ANVIL_UPRIGHT := 370.0 ## Horizon anvil crown height; the rain curtain reaches the waterline.
const ANVIL_OVERHEAD := 860.0
const CURTAIN_HEIGHT := 420.0
const CURTAIN_ARC := deg_to_rad(52.0)
const CURTAIN_COLS := 32
const FLASH_DECAY := 7.0

const LIT_COLOR := Color(0.56, 0.52, 0.78)
const MID_COLOR := Color(0.34, 0.31, 0.55)
const SHADOW_COLOR := Color(0.14, 0.13, 0.28)
const RIM_COLOR := Color(0.88, 0.86, 1.0)
const FLASH_COLOR := Color(0.86, 0.80, 1.0)
const CURTAIN_COLOR := Color(0.26, 0.28, 0.42)

var _built := false
var _anvil: MeshInstance3D
var _anvil_mat: ShaderMaterial
var _curtain: MeshInstance3D
var _curtain_mat: ShaderMaterial
var _local: RainFront.LocalRain
var _rng := RandomNumberGenerator.new()
var _sheet_timer := 1.0
var _sheet_flash := 0.0
var _flood_level := 0.0


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = hash(["thunder_front_sheet"])
	_sheet_timer = _rng.randf_range(1.0, 2.8)

	_anvil_mat = ShaderMaterial.new()
	_anvil_mat.shader = THUNDER_SHADER
	_anvil_mat.render_priority = -10
	_anvil = MeshInstance3D.new()
	_anvil.name = &"ThunderAnvil"
	_anvil.mesh = CloudMeshes.make_thunder_anvil(900.0, 680.0)
	_anvil.material_override = _anvil_mat
	_anvil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_anvil)

	_curtain_mat = ShaderMaterial.new()
	_curtain_mat.shader = RAIN_CURTAIN_SHADER
	_curtain_mat.render_priority = -8
	_curtain = MeshInstance3D.new()
	_curtain.name = &"RainCurtainFoot"
	_curtain.mesh = CloudMeshes.make_horizon_arc_curtain(SLOT_RADIUS, CURTAIN_ARC, CURTAIN_HEIGHT, CURTAIN_COLS)
	_curtain.material_override = _curtain_mat
	_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curtain)

	_local = RainFront.attach_local_rain(self)


func update_state(ctx: WeatherContext) -> void:
	if ctx == null:
		return
	if not _built:
		_build()

	var anchor := Vector3(ctx.cam_pos.x, ctx.flood_level, ctx.cam_pos.z)
	if is_inside_tree():
		global_position = anchor
	else:
		position = anchor

	var dt := clampf(ctx.dt, 0.0, 0.1)
	var approach := clampf(ctx.approach, 0.0, 1.0)
	var advance := smoothstep(0.55, 1.0, approach)
	var sky_vis := smoothstep(0.0, 0.30, approach)
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	_flood_level = ctx.flood_level
	var alt := clampf(ctx.altitude_visual, 0.0, 1.0)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)

	_sheet_timer -= dt
	if _sheet_timer <= 0.0:
		_sheet_flash = _rng.randf_range(0.75, 1.15)
		_sheet_timer = _rng.randf_range(2.4, 5.8)
	_sheet_flash *= exp(-FLASH_DECAY * dt)

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var radial := Vector3(sin(slot_angle), 0.0, cos(slot_angle))

	_anvil.position = radial * lerpf(SLOT_RADIUS, OVERHEAD_RADIUS, advance) \
		+ Vector3.UP * lerpf(ANVIL_UPRIGHT, ANVIL_OVERHEAD, advance)
	_anvil.rotation.y = slot_angle + advance * 0.35
	var wide := lerpf(1.25, 1.35, advance)
	_anvil.scale = Vector3(wide, lerpf(1.0, 0.90, advance), wide)
	var anvil_opacity := sky_vis * lerpf(0.86, 1.0, approach)
	_anvil.visible = anvil_opacity >= 0.02
	if _anvil.visible:
		var overcast := clampf(0.52 + 0.32 * approach + 0.16 * squall, 0.0, 1.0)
		apply_sky_common(_anvil_mat, ctx)
		_anvil_mat.set_shader_parameter(&"lit_color", LIT_COLOR)
		_anvil_mat.set_shader_parameter(&"mid_color", MID_COLOR)
		_anvil_mat.set_shader_parameter(&"shadow_color", SHADOW_COLOR)
		_anvil_mat.set_shader_parameter(&"rim_color", RIM_COLOR)
		_anvil_mat.set_shader_parameter(&"flash_color", FLASH_COLOR)
		_anvil_mat.set_shader_parameter(&"overcast", overcast)
		_anvil_mat.set_shader_parameter(&"opacity", anvil_opacity)
		_anvil_mat.set_shader_parameter(&"sheet_flash", _sheet_flash * (0.65 + 0.35 * squall))

	var curtain_opacity := sky_vis * (1.0 - advance) * lerpf(0.75, 1.0, squall)
	_curtain.visible = curtain_opacity >= 0.02
	if _curtain.visible:
		_curtain.rotation.y = slot_angle
		apply_sky_common(_curtain_mat, ctx)
		_curtain_mat.set_shader_parameter(&"rain_color", CURTAIN_COLOR)
		_curtain_mat.set_shader_parameter(&"opacity", curtain_opacity)
		_curtain_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_curtain_mat.set_shader_parameter(&"slant", 0.22)

	var fx := ramp * alt * lerpf(0.55, 1.0, squall)
	if _local != null:
		_local.update_state(ctx, fx)


func on_strike_warned(at: Vector3) -> void:
	LightningBolt.spawn_telegraph(self, at, Weather.STRIKE_TELEGRAPH, _flood_level)


func on_strike_resolved(at: Vector3) -> void:
	LightningBolt.spawn_bolt(self, at, _flood_level)
	if rig != null and is_instance_valid(rig) and rig.has_method(&"pulse_flash"):
		rig.call(&"pulse_flash", 0.95, Color(0.78, 0.86, 1.0))


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.85 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.55, ramp)
	off.cel_lum_gain_mul = lerpf(1.0, 1.18, ramp)
	off.ambient_tint = Color(0.54, 0.50, 0.76)
	off.ambient_tint_weight = 0.42 * k
	off.ambient_energy_scale = lerpf(1.0, 0.78, ramp)
	off.cel_shadow_tint = Color(0.46, 0.40, 0.72)
	off.cel_highlight_tint = Color(0.74, 0.70, 0.94)
	off.cel_tint_weight = 0.40 * k
	off.fog_tint = Color(0.46, 0.45, 0.68)
	off.fog_tint_weight = 0.35 * k
	off.horizon_tint = Color(0.40, 0.38, 0.62)
	off.horizon_tint_weight = 0.45 * k
	return off
