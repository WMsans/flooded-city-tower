class_name WindFront
extends WeatherFrontPiece
## Cyclone front: windswept dusty horizon clouds, sky ribbons, local Wind Waker ribbons and motes.

const CLOUD_SHADER := preload("res://game/look/weather/shaders/cloud_puff.gdshader")
const MOTE_SHADER := preload("res://game/look/weather/shaders/rain_streak.gdshader")

const SLOT_RADIUS := 2500.0
const CLOUD_COUNT := 5
const SKY_RIBBONS := 18
const LOCAL_RIBBONS := 42
const MOTE_AMOUNT := 90

const LIT_COLOR := Color(1.0, 0.91, 0.72)
const MID_COLOR := Color(0.86, 0.76, 0.58)
const SHADOW_COLOR := Color(0.56, 0.47, 0.40)
const RIM_COLOR := Color(1.0, 0.84, 0.52)
const RIBBON_TINT := Color(1.0, 0.97, 0.88)

var _built := false
var _clouds: Array[Dictionary] = []
var _sky_ribbons: WindRibbons
var _local_ribbons: WindRibbons
var _motes: GPUParticles3D
var _mote_proc: ParticleProcessMaterial
var _mote_mat: ShaderMaterial


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["wind_front", CLOUD_COUNT])
	for i in CLOUD_COUNT:
		var width := rng.randf_range(520.0, 760.0)
		var height := rng.randf_range(95.0, 130.0)
		var mesh := CloudMeshes.make_cumulus_cluster(200 + i, 7, width, height)
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "WindCloud%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_clouds.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.30, 0.30, float(i) / float(CLOUD_COUNT - 1)),
			radius = SLOT_RADIUS * rng.randf_range(0.95, 1.06),
			height = rng.randf_range(420.0, 740.0),
			scale_wide = rng.randf_range(1.5, 1.9),
			scale_flat = rng.randf_range(0.46, 0.64),
			scale_depth = rng.randf_range(0.72, 0.95),
			tilt = deg_to_rad(rng.randf_range(-12.0, -5.0)),
			yaw = rng.randf_range(-0.25, 0.25),
			drift_angle = 0.0,
			phase = rng.randf() * TAU,
		})

	_sky_ribbons = WindRibbons.new()
	_sky_ribbons.name = &"SkyWindRibbons"
	_sky_ribbons.sky_mode = true
	add_child(_sky_ribbons)
	_sky_ribbons.configure(SKY_RIBBONS, 500.0, 25.0, 2350.0, -6)

	_local_ribbons = WindRibbons.new()
	_local_ribbons.name = &"LocalWindRibbons"
	_local_ribbons.sky_mode = false
	add_child(_local_ribbons)
	_local_ribbons.configure(LOCAL_RIBBONS, 11.0, 0.32, 26.0, 2)

	_mote_proc = ParticleProcessMaterial.new()
	_mote_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_mote_proc.emission_box_extents = Vector3(13.0, 5.0, 13.0)
	_mote_proc.gravity = Vector3.ZERO
	_mote_proc.direction = Vector3.FORWARD
	_mote_proc.spread = 10.0
	_mote_proc.initial_velocity_min = 5.0
	_mote_proc.initial_velocity_max = 11.0
	_mote_mat = ShaderMaterial.new()
	_mote_mat.shader = MOTE_SHADER
	_mote_mat.render_priority = 1
	_mote_mat.set_shader_parameter(&"streak_width", 0.16)
	_mote_mat.set_shader_parameter(&"streak_length", 0.5)
	_mote_mat.set_shader_parameter(&"streak_color", Color(0.96, 0.86, 0.66))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _mote_mat
	_motes = GPUParticles3D.new()
	_motes.name = &"DustMotes"
	_motes.amount = MOTE_AMOUNT
	_motes.lifetime = 1.8
	_motes.local_coords = false
	_motes.process_material = _mote_proc
	_motes.draw_pass_1 = quad
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.visible = false
	_motes.emitting = false
	add_child(_motes)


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
	var sky_vis := clampf(approach / 0.15, 0.0, 1.0)
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var alt := clampf(ctx.altitude_visual, 0.0, 1.0)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)

	var heading := ctx.heading
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var drift_speed := 30.0 + 55.0 * squall
	var overcast := clampf(0.18 + 0.22 * approach + 0.12 * squall, 0.0, 1.0)

	for c in _clouds:
		var node: MeshInstance3D = c.node
		var base_angle := slot_angle + float(c.lateral)
		var radial := Vector3(sin(base_angle), 0.0, cos(base_angle))
		var tangent := Vector3(radial.z, 0.0, -radial.x)
		var drift_angle := float(c.drift_angle) + (tangent.dot(heading) / maxf(float(c.radius), 1.0)) * drift_speed * dt
		c.drift_angle = drift_angle
		var angle := base_angle + drift_angle
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var bob := sin(ctx.time * 0.35 + float(c.phase)) * 10.0
		node.position = dir * float(c.radius) + Vector3.UP * (float(c.height) + bob)
		node.rotation = Vector3(0.0, slot_angle + PI * 0.5 + float(c.yaw), float(c.tilt))
		node.scale = Vector3(float(c.scale_wide), float(c.scale_flat), float(c.scale_depth))
		var opacity := sky_vis * lerpf(0.72, 0.96, approach)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = c.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"lit_color", LIT_COLOR)
		mat.set_shader_parameter(&"mid_color", MID_COLOR)
		mat.set_shader_parameter(&"shadow_color", SHADOW_COLOR)
		mat.set_shader_parameter(&"rim_color", RIM_COLOR)
		mat.set_shader_parameter(&"overcast", overcast)
		mat.set_shader_parameter(&"opacity", opacity)

	_sky_ribbons.visible = sky_vis > 0.01
	_sky_ribbons.update_state(ctx, 2.2 * sky_vis, 115.0, 0.95 * sky_vis, RIBBON_TINT, 1.05)

	var rate := 10.0
	var speed := 18.0
	var local_opacity := 0.60
	var curl := 0.55
	match ctx.squall_phase:
		&"telegraph":
			rate = 24.0
			speed = 28.0
			local_opacity = 0.95
			curl = 0.85
		&"squall":
			rate = 38.0
			speed = 40.0
			local_opacity = 1.0
			curl = 1.25
	_local_ribbons.update_state(ctx, rate * ramp * alt, speed * alt, local_opacity * ramp, RIBBON_TINT, curl)

	var wind_fade := 1.0
	if ctx.shelter != null:
		wind_fade = 1.0 - clampf(ctx.shelter.wind_cover, 0.0, 1.0) * 0.85
	var dust := ramp * alt \
		* lerpf(0.60, 1.0, squall) * wind_fade
	_update_motes(ctx, dust, heading)


func _update_motes(ctx: WeatherContext, amount: float, heading: Vector3) -> void:
	var k := clampf(amount, 0.0, 1.0)
	var show := k > 0.01
	_motes.visible = show
	_motes.emitting = show
	if not show:
		return
	_motes.amount_ratio = clampf(k, 0.05, 1.0)
	var emitter_pos := ctx.cam_pos + Vector3.UP * 1.5
	if _motes.is_inside_tree():
		_motes.global_position = emitter_pos
	else:
		_motes.position = emitter_pos
	_mote_proc.direction = heading
	_mote_mat.set_shader_parameter(&"wind_dir", heading)
	_mote_mat.set_shader_parameter(&"opacity", clampf(k * 0.42, 0.0, 1.0))
	_mote_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	_mote_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	_mote_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	_mote_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	_mote_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	if ctx.shelter != null:
		if ctx.shelter.roof_height_tex != null:
			_mote_mat.set_shader_parameter(&"roof_height_tex", ctx.shelter.roof_height_tex)
		_mote_mat.set_shader_parameter(&"grid_origin_xz", ctx.shelter.grid_origin_xz)
		_mote_mat.set_shader_parameter(&"grid_span", ctx.shelter.grid_span)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.25 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.92, k)
	off.ambient_tint = Color(1.0, 0.86, 0.66)
	off.ambient_tint_weight = 0.28 * k
	off.ambient_energy_scale = lerpf(1.0, 0.95, k)
	off.cel_shadow_tint = Color(0.72, 0.58, 0.42)
	off.cel_highlight_tint = Color(1.0, 0.90, 0.72)
	off.cel_tint_weight = 0.22 * k
	off.fog_tint = Color(0.94, 0.82, 0.64)
	off.fog_tint_weight = 0.18 * k
	off.horizon_tint = Color(0.96, 0.78, 0.52)
	off.horizon_tint_weight = 0.35 * k
	return off
