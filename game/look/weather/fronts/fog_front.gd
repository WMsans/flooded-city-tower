class_name FogFront
extends WeatherFrontPiece
## Fog front: two stacked pale mist-wall strata across the horizon and soft local drifting mist wisps.

const BANK_SHADER := preload("res://game/look/weather/shaders/fog_bank.gdshader")

const STRATA_COUNT := 2
const WISP_AMOUNT := 56
const WISP_PRIORITY := 1
const MIST_LIGHT := Color(0.94, 0.96, 0.99)
const MIST_DEEP := Color(0.76, 0.82, 0.90)

var _built := false
var _strata: Array[Dictionary] = []
var _wisp_node: GPUParticles3D
var _wisp_proc: ParticleProcessMaterial
var _wisp_mat: ShaderMaterial


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true

	for i in STRATA_COUNT:
		var radius := 2480.0 if i == 0 else 2640.0
		var arc := deg_to_rad(64.0 if i == 0 else 50.0)
		var height := 280.0 if i == 0 else 470.0
		var cols := 36 if i == 0 else 30
		var mat := ShaderMaterial.new()
		mat.shader = BANK_SHADER
		mat.render_priority = -10
		mat.set_shader_parameter(&"billboard_mode", 0.0)
		mat.set_shader_parameter(&"mist_light", MIST_LIGHT)
		mat.set_shader_parameter(&"mist_deep", MIST_DEEP)
		mat.set_shader_parameter(&"drift_speed", 0.22)
		var node := MeshInstance3D.new()
		node.name = "FogBank%d" % i
		node.mesh = CloudMeshes.make_horizon_arc_curtain(radius, arc, height, cols)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_strata.append({
			node = node,
			mat = mat,
			opacity_mul = 0.92 if i == 0 else 0.78,
			secondary = i > 0,
		})

	_wisp_mat = ShaderMaterial.new()
	_wisp_mat.shader = BANK_SHADER
	_wisp_mat.render_priority = WISP_PRIORITY
	_wisp_mat.set_shader_parameter(&"billboard_mode", 1.0)
	_wisp_mat.set_shader_parameter(&"mist_light", MIST_LIGHT)
	_wisp_mat.set_shader_parameter(&"mist_deep", MIST_DEEP)
	var wisp_quad := QuadMesh.new()
	wisp_quad.size = Vector2(1.0, 1.0)
	wisp_quad.material = _wisp_mat
	_wisp_proc = ParticleProcessMaterial.new()
	_wisp_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_wisp_proc.emission_box_extents = Vector3(16.0, 5.0, 16.0)
	_wisp_proc.gravity = Vector3(0.0, 0.05, 0.0)
	_wisp_proc.direction = Vector3.FORWARD
	_wisp_proc.spread = 70.0
	_wisp_proc.initial_velocity_min = 0.5
	_wisp_proc.initial_velocity_max = 1.4
	_wisp_proc.scale_min = 2.2
	_wisp_proc.scale_max = 3.8
	_wisp_proc.turbulence_enabled = true
	_wisp_proc.turbulence_noise_strength = 0.35
	_wisp_node = GPUParticles3D.new()
	_wisp_node.name = &"FogMistWisps"
	_wisp_node.amount = WISP_AMOUNT
	_wisp_node.lifetime = 4.8
	_wisp_node.local_coords = false
	_wisp_node.process_material = _wisp_proc
	_wisp_node.draw_pass_1 = wisp_quad
	_wisp_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wisp_node.visible = false
	_wisp_node.emitting = false
	add_child(_wisp_node)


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
	var advance := smoothstep(0.0, 1.0, approach)
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var alt := clampf(ctx.altitude_visual, 0.0, 1.0)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var pull := lerpf(1.0, 0.95, advance)
	var grow := lerpf(0.85, 1.0, advance)

	for s in _strata:
		var node: MeshInstance3D = s.node
		var secondary_fade := smoothstep(0.25, 0.85, approach) if bool(s.secondary) else 1.0
		var opacity := sky_vis * secondary_fade * float(s.opacity_mul) * lerpf(0.62, 0.96, approach)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		node.position = Vector3.ZERO
		node.rotation.y = slot_angle
		node.scale = Vector3(pull, grow, pull)
		var mat: ShaderMaterial = s.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"billboard_mode", 0.0)
		mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		mat.set_shader_parameter(&"opacity", opacity)
		mat.set_shader_parameter(&"overcast", clampf(0.20 + 0.50 * approach, 0.0, 1.0))

	_update_wisps(ctx, ramp, alt, squall)


func _update_wisps(ctx: WeatherContext, ramp: float, alt: float, squall: float) -> void:
	var k := clampf(ramp * alt * lerpf(0.65, 1.0, squall), 0.0, 1.0)
	var show := k > 0.01
	_wisp_node.visible = show
	_wisp_node.emitting = show
	if not show:
		return
	_wisp_node.amount_ratio = clampf(k, 0.05, 1.0)
	var p := ctx.cam_pos + Vector3.UP * 1.8
	if _wisp_node.is_inside_tree():
		_wisp_node.global_position = p
	else:
		_wisp_node.position = p
	var heading := ctx.heading
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
	_wisp_proc.direction = heading
	_wisp_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	_wisp_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	_wisp_mat.set_shader_parameter(&"opacity", clampf(0.85 * k, 0.0, 1.0))
	_wisp_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	_wisp_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	_wisp_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	_wisp_mat.set_shader_parameter(&"overcast", clampf(0.20 + 0.50 * clampf(ctx.approach, 0.0, 1.0), 0.0, 1.0))


## Effective fog strength matching Weather._world_wide: highest player above flood, else the context fallback.
func _effective_strength(ctx: WeatherContext) -> float:
	var weather := ctx.weather
	if weather != null and is_instance_valid(weather) and is_inside_tree():
		var tree := get_tree()
		if tree != null:
			var high := ctx.flood_level
			for node in tree.get_nodes_in_group(&"player"):
				if node is Node3D and is_instance_valid(node):
					high = maxf(high, (node as Node3D).global_position.y)
			return weather.strength_at(high)
	return clampf(ctx.altitude_force, 0.1, 1.0)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	if ctx == null:
		return off
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	if ramp <= 0.0:
		return off
	var eff := ramp * _effective_strength(ctx)
	off.overcast = 0.5 * ramp
	off.fog_density_add = Weather.FOG * eff
	off.fog_sky_affect = clampf(eff * 1.15, 0.0, 0.85)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.dir_energy_scale = lerpf(1.0, 0.86, ramp)
	off.ambient_tint = Color(0.74, 0.80, 0.88)
	off.ambient_tint_weight = 0.30 * k
	off.ambient_energy_scale = lerpf(1.0, 0.92, ramp)
	off.cel_shadow_tint = Color(0.70, 0.76, 0.86)
	off.cel_highlight_tint = Color(0.86, 0.90, 0.96)
	off.cel_tint_weight = 0.24 * k
	off.fog_tint = Color(0.82, 0.86, 0.90)
	off.fog_tint_weight = 0.42 * k
	return off
