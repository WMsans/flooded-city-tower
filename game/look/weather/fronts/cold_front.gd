class_name ColdFront
extends WeatherFrontPiece
## Cold Snap front: glacial cloud wall with diagonal snow-veil curtains, local snowflakes and whiteout sheets.

const FROST_SHADER := preload("res://game/look/weather/shaders/frost_cloud.gdshader")
const RAIN_CURTAIN_SHADER := preload("res://game/look/weather/shaders/rain_curtain.gdshader")
const SNOW_SHADER := preload("res://game/look/weather/shaders/snow_flake.gdshader")

const SLOT_RADIUS := 2500.0
const CURTAIN_HEIGHT := 440.0
const CURTAIN_ARC := deg_to_rad(56.0)
const SNOW_AMOUNT := 380
const VEIL_AMOUNT := 48
const LOCAL_PRIORITY := 2

const LIT_COLOR := Color(0.96, 0.99, 1.0)
const MID_COLOR := Color(0.76, 0.90, 0.96)
const SHADOW_COLOR := Color(0.48, 0.68, 0.82)
const RIM_COLOR := Color(0.90, 0.98, 1.0)
const CURTAIN_COLOR := Color(0.82, 0.92, 0.98)

var _built := false
var _wall: Array[Dictionary] = []
var _curtains: Array[Dictionary] = []
var _snow_node: GPUParticles3D
var _snow_proc: ParticleProcessMaterial
var _snow_mat: ShaderMaterial
var _veil_node: GPUParticles3D
var _veil_proc: ParticleProcessMaterial
var _veil_mat: ShaderMaterial


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["cold_front", 5])

	for i in 4:
		var width := rng.randf_range(760.0, 920.0)
		var height := rng.randf_range(300.0, 380.0)
		var mesh := CloudMeshes.make_storm_shelf(300 + i, width, height, 0.35)
		var mat := ShaderMaterial.new()
		mat.shader = FROST_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "GlacialShelf%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_wall.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.30, 0.30, float(i) / 3.0) + rng.randf_range(-0.03, 0.03),
			radius = rng.randf_range(2440.0, 2560.0),
			height = rng.randf_range(220.0, 320.0),
			scale_wide = rng.randf_range(1.05, 1.30),
			scale_flat = rng.randf_range(0.90, 1.15),
			scale_depth = rng.randf_range(0.85, 1.05),
			yaw = rng.randf_range(-0.15, 0.15),
			phase = rng.randf() * TAU,
		})

	for i in 5:
		var lobes := rng.randi_range(6, 9)
		var width := rng.randf_range(420.0, 560.0)
		var height := rng.randf_range(150.0, 210.0)
		var mesh := CloudMeshes.make_cumulus_cluster(320 + i, lobes, width, height)
		var mat := ShaderMaterial.new()
		mat.shader = FROST_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "GlacialBillow%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_wall.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.34, 0.34, float(i) / 4.0) + rng.randf_range(-0.04, 0.04),
			radius = rng.randf_range(2470.0, 2640.0),
			height = rng.randf_range(400.0, 700.0),
			scale_wide = rng.randf_range(1.10, 1.45),
			scale_flat = rng.randf_range(0.85, 1.05),
			scale_depth = rng.randf_range(0.85, 1.05),
			yaw = rng.randf_range(-0.18, 0.18),
			phase = rng.randf() * TAU,
		})

	for i in 2:
		var radius := 2420.0 if i == 0 else 2560.0
		var arc := CURTAIN_ARC if i == 0 else CURTAIN_ARC * 0.82
		var height := CURTAIN_HEIGHT if i == 0 else CURTAIN_HEIGHT * 0.82
		var cols := 36 if i == 0 else 28
		var mat := ShaderMaterial.new()
		mat.shader = RAIN_CURTAIN_SHADER
		mat.render_priority = -8
		var node := MeshInstance3D.new()
		node.name = "SnowVeilCurtain%d" % i
		node.mesh = CloudMeshes.make_horizon_arc_curtain(radius, arc, height, cols)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_curtains.append({
			node = node,
			mat = mat,
			opacity_mul = 0.95 if i == 0 else 0.78,
			slant = 0.32 if i == 0 else 0.42,
		})

	_snow_mat = ShaderMaterial.new()
	_snow_mat.shader = SNOW_SHADER
	_snow_mat.render_priority = LOCAL_PRIORITY
	_snow_mat.set_shader_parameter(&"veil_mix", 0.0)
	_snow_mat.set_shader_parameter(&"swirl_amp", 0.55)
	_snow_mat.set_shader_parameter(&"flake_color", Color(0.96, 0.98, 1.0))
	_snow_mat.set_shader_parameter(&"flake_rim", Color(0.72, 0.90, 1.0))
	var snow_quad := QuadMesh.new()
	snow_quad.size = Vector2(0.18, 0.18)
	snow_quad.material = _snow_mat
	_snow_proc = ParticleProcessMaterial.new()
	_snow_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_snow_proc.emission_box_extents = Vector3(15.0, 7.0, 15.0)
	_snow_proc.gravity = Vector3(0.0, -1.4, 0.0)
	_snow_proc.spread = 25.0
	_snow_proc.initial_velocity_min = 1.6
	_snow_proc.initial_velocity_max = 3.2
	_snow_proc.scale_min = 0.7
	_snow_proc.scale_max = 1.25
	_snow_node = GPUParticles3D.new()
	_snow_node.name = &"Snowflakes"
	_snow_node.amount = SNOW_AMOUNT
	_snow_node.lifetime = 4.0
	_snow_node.local_coords = false
	_snow_node.process_material = _snow_proc
	_snow_node.draw_pass_1 = snow_quad
	_snow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow_node.visible = false
	_snow_node.emitting = false
	add_child(_snow_node)

	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = SNOW_SHADER
	_veil_mat.render_priority = LOCAL_PRIORITY
	_veil_mat.set_shader_parameter(&"veil_mix", 1.0)
	_veil_mat.set_shader_parameter(&"swirl_amp", 1.25)
	_veil_mat.set_shader_parameter(&"veil_color", Color(0.86, 0.94, 1.0))
	var veil_quad := QuadMesh.new()
	veil_quad.size = Vector2(1.4, 3.2)
	veil_quad.material = _veil_mat
	_veil_proc = ParticleProcessMaterial.new()
	_veil_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_veil_proc.emission_box_extents = Vector3(16.0, 7.0, 16.0)
	_veil_proc.gravity = Vector3(0.0, -0.6, 0.0)
	_veil_proc.spread = 18.0
	_veil_proc.initial_velocity_min = 4.0
	_veil_proc.initial_velocity_max = 8.0
	_veil_proc.scale_min = 0.8
	_veil_proc.scale_max = 1.25
	_veil_node = GPUParticles3D.new()
	_veil_node.name = &"BlizzardSheets"
	_veil_node.amount = VEIL_AMOUNT
	_veil_node.lifetime = 1.8
	_veil_node.local_coords = false
	_veil_node.process_material = _veil_proc
	_veil_node.draw_pass_1 = veil_quad
	_veil_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil_node.visible = false
	_veil_node.emitting = false
	add_child(_veil_node)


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
	var sky_vis := smoothstep(0.0, 0.25, approach)
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var alt := clampf(ctx.altitude_visual, 0.0, 1.0)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var overcast := clampf(0.32 + 0.34 * approach + 0.16 * squall, 0.0, 1.0)

	for c in _wall:
		var node: MeshInstance3D = c.node
		var angle := slot_angle + float(c.lateral)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var bob := sin(ctx.time * 0.28 + float(c.phase)) * 8.0
		node.position = dir * float(c.radius) + Vector3.UP * (float(c.height) + bob)
		node.rotation.y = slot_angle + float(c.yaw)
		node.scale = Vector3(float(c.scale_wide), float(c.scale_flat), float(c.scale_depth))
		var opacity := sky_vis * lerpf(0.78, 0.98, approach)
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

	for c in _curtains:
		var node: MeshInstance3D = c.node
		node.rotation.y = slot_angle
		var opacity := sky_vis * float(c.opacity_mul) * lerpf(0.70, 1.0, squall)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = c.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"rain_color", CURTAIN_COLOR)
		mat.set_shader_parameter(&"opacity", opacity)
		mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		mat.set_shader_parameter(&"slant", float(c.slant))

	var base_fx := ramp * alt * lerpf(0.55, 1.0, squall)
	var cover := 0.0
	if ctx.shelter != null:
		cover = maxf(clampf(ctx.shelter.roof_cover, 0.0, 1.0), clampf(ctx.shelter.wind_cover, 0.0, 1.0))
	var veil_atten := 1.0 - cover * 0.92
	_update_snow(ctx, base_fx, base_fx * veil_atten)


func _update_snow(ctx: WeatherContext, flake_k: float, veil_k: float) -> void:
	var heading := ctx.heading
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
	var fall := Vector3(heading.x * 0.45, -1.0, heading.z * 0.45).normalized()

	var show_flakes := flake_k > 0.01
	_snow_node.visible = show_flakes
	_snow_node.emitting = show_flakes
	if show_flakes:
		_snow_node.amount_ratio = clampf(flake_k, 0.05, 1.0)
		var p := ctx.cam_pos + Vector3.UP * 1.5
		if _snow_node.is_inside_tree():
			_snow_node.global_position = p
		else:
			_snow_node.position = p
		_snow_proc.direction = fall
		_push_snow_mat(_snow_mat, ctx, fall, clampf(flake_k * 0.95, 0.0, 1.0))

	var show_veil := veil_k > 0.01
	_veil_node.visible = show_veil
	_veil_node.emitting = show_veil
	if show_veil:
		_veil_node.amount_ratio = clampf(veil_k, 0.05, 1.0)
		var p := ctx.cam_pos + Vector3.UP * 1.5
		if _veil_node.is_inside_tree():
			_veil_node.global_position = p
		else:
			_veil_node.position = p
		_veil_proc.direction = fall
		_push_snow_mat(_veil_mat, ctx, fall, clampf(veil_k * 0.75, 0.0, 1.0))


func _push_snow_mat(mat: ShaderMaterial, ctx: WeatherContext, fall: Vector3, opacity: float) -> void:
	mat.set_shader_parameter(&"fall_dir", fall)
	mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	mat.set_shader_parameter(&"opacity", opacity)
	if ctx.shelter == null:
		return
	if ctx.shelter.roof_height_tex != null:
		mat.set_shader_parameter(&"roof_height_tex", ctx.shelter.roof_height_tex)
	mat.set_shader_parameter(&"grid_origin_xz", ctx.shelter.grid_origin_xz)
	mat.set_shader_parameter(&"grid_span", ctx.shelter.grid_span)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.55 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.80, ramp)
	off.ambient_tint = Color(0.76, 0.88, 0.96)
	off.ambient_tint_weight = 0.30 * k
	off.ambient_energy_scale = lerpf(1.0, 0.92, ramp)
	off.cel_shadow_tint = Color(0.62, 0.78, 0.92)
	off.cel_highlight_tint = Color(0.88, 0.96, 1.0)
	off.cel_tint_weight = 0.35 * k
	off.fog_tint = Color(0.78, 0.90, 0.96)
	off.fog_tint_weight = 0.35 * k
	off.horizon_tint = Color(0.78, 0.90, 0.98)
	off.horizon_tint_weight = 0.40 * k
	return off
