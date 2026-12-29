class_name HeatFront
extends WeatherFrontPiece
## Heatwave front: burnt-orange horizon mirage, wispy scorched sky streaks, rising heat shimmer and ember motes.

const DOME_SHADER := preload("res://game/look/weather/shaders/heat_dome.gdshader")
const SHIMMER_SHADER := preload("res://game/look/weather/shaders/heat_shimmer.gdshader")
const CLOUD_SHADER := preload("res://game/look/weather/shaders/cloud_puff.gdshader")
const MOTE_SHADER := preload("res://game/look/weather/shaders/rain_streak.gdshader")

const SLOT_RADIUS := 2460.0
const DOME_HEIGHT := 340.0
const DOME_ARC := deg_to_rad(58.0)
const DOME_COLS := 36
const STREAK_COUNT := 5
const SHIMMER_AMOUNT := 40
const EMBER_AMOUNT := 110

const STREAK_LIT := Color(1.0, 0.80, 0.50)
const STREAK_MID := Color(0.88, 0.58, 0.28)
const STREAK_SHADOW := Color(0.48, 0.28, 0.16)
const STREAK_RIM := Color(1.0, 0.90, 0.62)

var _built := false
var _dome: MeshInstance3D
var _dome_mat: ShaderMaterial
var _streaks: Array[Dictionary] = []
var _shimmer_node: GPUParticles3D
var _shimmer_proc: ParticleProcessMaterial
var _shimmer_mat: ShaderMaterial
var _ember_node: GPUParticles3D
var _ember_proc: ParticleProcessMaterial
var _ember_mat: ShaderMaterial


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["heat_front", STREAK_COUNT])

	_dome_mat = ShaderMaterial.new()
	_dome_mat.shader = DOME_SHADER
	_dome_mat.render_priority = -8
	_dome = MeshInstance3D.new()
	_dome.name = &"HeatMirageDome"
	_dome.mesh = CloudMeshes.make_horizon_arc_curtain(SLOT_RADIUS, DOME_ARC, DOME_HEIGHT, DOME_COLS)
	_dome.material_override = _dome_mat
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)

	for i in STREAK_COUNT:
		var width := rng.randf_range(600.0, 840.0)
		var height := rng.randf_range(70.0, 105.0)
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "ScorchedStreak%d" % i
		node.mesh = CloudMeshes.make_cumulus_cluster(500 + i, 7, width, height)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_streaks.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.34, 0.34, float(i) / float(STREAK_COUNT - 1)) + rng.randf_range(-0.03, 0.03),
			radius = SLOT_RADIUS * rng.randf_range(0.96, 1.06),
			height = rng.randf_range(560.0, 880.0),
			scale_wide = rng.randf_range(1.35, 1.85),
			scale_flat = rng.randf_range(0.32, 0.48),
			scale_depth = rng.randf_range(0.65, 0.90),
			yaw = rng.randf_range(-0.22, 0.22),
			phase = rng.randf() * TAU,
		})

	_shimmer_mat = ShaderMaterial.new()
	_shimmer_mat.shader = SHIMMER_SHADER
	_shimmer_mat.render_priority = 1
	var shimmer_quad := QuadMesh.new()
	shimmer_quad.size = Vector2(1.4, 3.0)
	shimmer_quad.material = _shimmer_mat
	_shimmer_proc = ParticleProcessMaterial.new()
	_shimmer_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_shimmer_proc.emission_box_extents = Vector3(14.0, 4.0, 14.0)
	_shimmer_proc.gravity = Vector3(0.0, 0.5, 0.0)
	_shimmer_proc.direction = Vector3.UP
	_shimmer_proc.spread = 18.0
	_shimmer_proc.initial_velocity_min = 0.8
	_shimmer_proc.initial_velocity_max = 2.0
	_shimmer_proc.scale_min = 0.75
	_shimmer_proc.scale_max = 1.25
	_shimmer_node = GPUParticles3D.new()
	_shimmer_node.name = &"HeatShimmerCards"
	_shimmer_node.amount = SHIMMER_AMOUNT
	_shimmer_node.lifetime = 2.2
	_shimmer_node.local_coords = false
	_shimmer_node.process_material = _shimmer_proc
	_shimmer_node.draw_pass_1 = shimmer_quad
	_shimmer_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shimmer_node.visible = false
	_shimmer_node.emitting = false
	add_child(_shimmer_node)

	_ember_mat = ShaderMaterial.new()
	_ember_mat.shader = MOTE_SHADER
	_ember_mat.render_priority = 2
	_ember_mat.set_shader_parameter(&"streak_width", 0.12)
	_ember_mat.set_shader_parameter(&"streak_length", 0.22)
	var ember_quad := QuadMesh.new()
	ember_quad.size = Vector2(1.0, 1.0)
	ember_quad.material = _ember_mat
	_ember_proc = ParticleProcessMaterial.new()
	_ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_ember_proc.emission_box_extents = Vector3(15.0, 6.0, 15.0)
	_ember_proc.gravity = Vector3(0.0, 0.35, 0.0)
	_ember_proc.direction = Vector3.UP
	_ember_proc.spread = 45.0
	_ember_proc.initial_velocity_min = 1.2
	_ember_proc.initial_velocity_max = 3.4
	_ember_proc.scale_min = 0.7
	_ember_proc.scale_max = 1.4
	_ember_node = GPUParticles3D.new()
	_ember_node.name = &"EmberMotes"
	_ember_node.amount = EMBER_AMOUNT
	_ember_node.lifetime = 2.8
	_ember_node.local_coords = false
	_ember_node.process_material = _ember_proc
	_ember_node.draw_pass_1 = ember_quad
	_ember_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ember_node.visible = false
	_ember_node.emitting = false
	add_child(_ember_node)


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

	var approach := clampf(ctx.approach, 0.0, 1.0)
	var sky_vis := smoothstep(0.0, 0.30, approach)
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var alt := clampf(ctx.altitude_visual, 0.0, 1.0)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)
	var flare := 1.0 if ctx.squall_phase == &"squall" else squall

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var overcast := clampf(0.16 + 0.18 * approach + 0.10 * flare, 0.0, 1.0)

	var dome_opacity := sky_vis * lerpf(0.70, 1.0, approach) * lerpf(0.85, 1.0, flare)
	_dome.visible = dome_opacity >= 0.02
	if _dome.visible:
		_dome.rotation.y = slot_angle
		apply_sky_common(_dome_mat, ctx)
		_dome_mat.set_shader_parameter(&"flare", flare)
		_dome_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_dome_mat.set_shader_parameter(&"opacity", dome_opacity)

	for s in _streaks:
		var node: MeshInstance3D = s.node
		var angle := slot_angle + float(s.lateral)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var bob := sin(ctx.time * 0.22 + float(s.phase)) * 7.0
		node.position = dir * float(s.radius) + Vector3.UP * (float(s.height) + bob)
		node.rotation.y = slot_angle + float(s.yaw)
		node.scale = Vector3(float(s.scale_wide), float(s.scale_flat), float(s.scale_depth))
		var opacity := sky_vis * lerpf(0.72, 0.96, approach)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = s.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"lit_color", STREAK_LIT)
		mat.set_shader_parameter(&"mid_color", STREAK_MID)
		mat.set_shader_parameter(&"shadow_color", STREAK_SHADOW)
		mat.set_shader_parameter(&"rim_color", STREAK_RIM)
		mat.set_shader_parameter(&"overcast", overcast)
		mat.set_shader_parameter(&"opacity", opacity)

	var shimmer_k := ramp * alt * lerpf(0.35, 1.0, flare)
	var ember_k := ramp * alt * lerpf(0.30, 1.0, flare)
	_update_shimmer(ctx, shimmer_k, flare)
	_update_embers(ctx, ember_k, flare)


func _update_shimmer(ctx: WeatherContext, k: float, flare: float) -> void:
	var show := k > 0.01
	_shimmer_node.visible = show
	_shimmer_node.emitting = show
	if not show:
		return
	_shimmer_node.amount_ratio = clampf(k, 0.05, 1.0)
	var p := ctx.cam_pos + Vector3.UP * 1.5
	if _shimmer_node.is_inside_tree():
		_shimmer_node.global_position = p
	else:
		_shimmer_node.position = p
	_shimmer_node.speed_scale = lerpf(1.0, 1.85, flare)
	_shimmer_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	_shimmer_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	_shimmer_mat.set_shader_parameter(&"opacity", clampf(lerpf(0.55, 0.95, k), 0.0, 1.0))
	_shimmer_mat.set_shader_parameter(&"speed", lerpf(1.4, 3.8, flare))
	_shimmer_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	_shimmer_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	_shimmer_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)


func _update_embers(ctx: WeatherContext, k: float, flare: float) -> void:
	var show := k > 0.01
	_ember_node.visible = show
	_ember_node.emitting = show
	if not show:
		return
	_ember_node.amount_ratio = clampf(k, 0.05, 1.0)
	var p := ctx.cam_pos + Vector3.UP * 1.5
	if _ember_node.is_inside_tree():
		_ember_node.global_position = p
	else:
		_ember_node.position = p
	_ember_node.speed_scale = lerpf(1.0, 2.1, flare)
	_ember_proc.turbulence_enabled = true
	_ember_proc.turbulence_noise_strength = 0.6 + 0.8 * flare
	var heading := ctx.heading
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
	var drift := Vector3(heading.x * 0.35, 0.55, heading.z * 0.35).normalized()
	_ember_proc.direction = drift
	_ember_mat.set_shader_parameter(&"wind_dir", drift)
	_ember_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	_ember_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	_ember_mat.set_shader_parameter(&"opacity", clampf(0.45 + 0.45 * k, 0.0, 0.95))
	_ember_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	_ember_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	_ember_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	var glow := Color(1.0, 0.58 + 0.16 * flare, 0.18 + 0.12 * flare)
	var lum := maxf(ctx.sky_luminance, 0.16)
	glow = Color(glow.r / lum, glow.g / lum, glow.b / lum)
	_ember_mat.set_shader_parameter(&"streak_color", glow)
	if ctx.shelter != null:
		if ctx.shelter.roof_height_tex != null:
			_ember_mat.set_shader_parameter(&"roof_height_tex", ctx.shelter.roof_height_tex)
		_ember_mat.set_shader_parameter(&"grid_origin_xz", ctx.shelter.grid_origin_xz)
		_ember_mat.set_shader_parameter(&"grid_span", ctx.shelter.grid_span)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	var flare := 1.0 if ctx.squall_phase == &"squall" else clampf(ctx.squall_intensity, 0.0, 1.0)
	off.overcast = 0.0
	off.dir_energy_scale = 1.0
	off.ambient_tint = Color(0.96, 0.62, 0.34)
	off.ambient_tint_weight = 0.55 * k
	off.ambient_energy_scale = lerpf(1.0, 1.06, ramp)
	off.cel_shadow_tint = Color(0.72, 0.34, 0.20)
	off.cel_highlight_tint = Color(1.0, 0.82, 0.38)
	off.cel_tint_weight = 0.50 * k
	off.cel_output_scale_mul = lerpf(1.0, 1.22, ramp * flare)
	off.fog_tint = Color(0.98, 0.58, 0.28)
	off.fog_tint_weight = 0.45 * k
	off.horizon_tint = Color(1.0, 0.66, 0.30)
	off.horizon_tint_weight = 0.55 * k
	off.cloud_clear = 0.85 * clampf(ctx.approach, 0.0, 1.0)
	return off
