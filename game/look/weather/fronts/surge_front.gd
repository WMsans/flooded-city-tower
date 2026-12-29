class_name SurgeFront
extends WeatherFrontPiece
## Surge front: low churning deep-teal squall wall, per-player scalding steam puffs, and waterline sea spray.

const WALL_SHADER := preload("res://game/look/weather/shaders/surge_wall.gdshader")
const STEAM_SHADER := preload("res://game/look/weather/shaders/surge_steam.gdshader")
const SPRAY_SHADER := preload("res://game/look/weather/shaders/fog_bank.gdshader")

const SLOT_RADIUS := 2520.0
const SHELF_COUNT := 5
const BILLOW_COUNT := 4
const STEAM_AMOUNT := 48
const SPRAY_AMOUNT := 64
const STEAM_PRIORITY := 3
const SPRAY_PRIORITY := 1
const SPRAY_Y := 3.25
const SPRAY_HALF_Y := 2.75

const CREST_COLOR := Color(0.28, 0.62, 0.62)
const MID_COLOR := Color(0.06, 0.26, 0.31)
const UNDER_COLOR := Color(0.02, 0.11, 0.15)
const FOAM_TURQUOISE := Color(0.55, 1.15, 1.05)
const FOAM_AMBER := Color(1.25, 0.68, 0.20)
const SPRAY_LIGHT := Color(0.78, 0.94, 0.93)
const SPRAY_DEEP := Color(0.36, 0.62, 0.64)

var _built := false
var _sky: Array[Dictionary] = []

var _steam: Dictionary = {}
var _steam_mat: ShaderMaterial
var _steam_proc: ParticleProcessMaterial
var _steam_quad: QuadMesh

var _spray_node: GPUParticles3D
var _spray_proc: ParticleProcessMaterial
var _spray_mat: ShaderMaterial


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _exit_tree() -> void:
	_clear_steam()


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["surge_front", SHELF_COUNT + BILLOW_COUNT])

	for i in SHELF_COUNT:
		var width := rng.randf_range(820.0, 1040.0)
		var height := rng.randf_range(190.0, 300.0)
		var mesh := CloudMeshes.make_storm_shelf(700 + i, width, height, 0.42)
		var mat := ShaderMaterial.new()
		mat.shader = WALL_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "SurgeShelf%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_sky.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.32, 0.32, float(i) / float(SHELF_COUNT - 1)) + rng.randf_range(-0.03, 0.03),
			radius = rng.randf_range(2440.0, 2580.0),
			base_y = 0.0,
			scale_wide = rng.randf_range(1.0, 1.28),
			scale_up = rng.randf_range(0.90, 1.10),
			scale_depth = rng.randf_range(0.80, 1.0),
			yaw = rng.randf_range(-0.16, 0.16),
			phase = rng.randf() * TAU,
			opacity_mul = rng.randf_range(0.94, 1.0),
		})

	for i in BILLOW_COUNT:
		var lobes := rng.randi_range(7, 9)
		var width := rng.randf_range(380.0, 520.0)
		var height := rng.randf_range(130.0, 190.0)
		var mesh := CloudMeshes.make_cumulus_cluster(760 + i, lobes, width, height)
		var mat := ShaderMaterial.new()
		mat.shader = WALL_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "SurgeBillow%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_sky.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.36, 0.36, float(i) / float(BILLOW_COUNT - 1)) + rng.randf_range(-0.04, 0.04),
			radius = rng.randf_range(2440.0, 2600.0),
			base_y = rng.randf_range(50.0, 140.0),
			scale_wide = rng.randf_range(1.05, 1.40),
			scale_up = rng.randf_range(0.90, 1.08),
			scale_depth = rng.randf_range(0.85, 1.05),
			yaw = rng.randf_range(-0.20, 0.20),
			phase = rng.randf() * TAU,
			opacity_mul = rng.randf_range(0.86, 0.96),
		})

	_steam_mat = ShaderMaterial.new()
	_steam_mat.shader = STEAM_SHADER
	_steam_mat.render_priority = STEAM_PRIORITY
	_steam_proc = ParticleProcessMaterial.new()
	_steam_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_steam_proc.emission_sphere_radius = 0.9
	_steam_proc.gravity = Vector3(0.0, 1.4, 0.0)
	_steam_proc.direction = Vector3.UP
	_steam_proc.spread = 32.0
	_steam_proc.initial_velocity_min = 1.4
	_steam_proc.initial_velocity_max = 2.8
	_steam_proc.scale_min = 0.9
	_steam_proc.scale_max = 1.8
	_steam_proc.turbulence_enabled = true
	_steam_proc.turbulence_noise_strength = 0.5
	_steam_quad = QuadMesh.new()
	_steam_quad.size = Vector2(1.0, 1.0)
	_steam_quad.material = _steam_mat

	_spray_mat = ShaderMaterial.new()
	_spray_mat.shader = SPRAY_SHADER
	_spray_mat.render_priority = SPRAY_PRIORITY
	_spray_mat.set_shader_parameter(&"billboard_mode", 1.0)
	_spray_mat.set_shader_parameter(&"mist_light", SPRAY_LIGHT)
	_spray_mat.set_shader_parameter(&"mist_deep", SPRAY_DEEP)
	_spray_mat.set_shader_parameter(&"drift_speed", 0.30)
	var spray_quad := QuadMesh.new()
	spray_quad.size = Vector2(1.0, 1.0)
	spray_quad.material = _spray_mat
	_spray_proc = ParticleProcessMaterial.new()
	_spray_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_spray_proc.emission_box_extents = Vector3(17.0, SPRAY_HALF_Y, 17.0)
	_spray_proc.gravity = Vector3(0.0, 0.35, 0.0)
	_spray_proc.direction = Vector3.FORWARD
	_spray_proc.spread = 70.0
	_spray_proc.initial_velocity_min = 0.8
	_spray_proc.initial_velocity_max = 2.2
	_spray_proc.scale_min = 1.6
	_spray_proc.scale_max = 3.2
	_spray_proc.turbulence_enabled = true
	_spray_proc.turbulence_noise_strength = 0.4
	_spray_node = GPUParticles3D.new()
	_spray_node.name = &"SurgeSprayMist"
	_spray_node.amount = SPRAY_AMOUNT
	_spray_node.lifetime = 2.8
	_spray_node.local_coords = false
	_spray_node.process_material = _spray_proc
	_spray_node.draw_pass_1 = spray_quad
	_spray_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spray_node.visible = false
	_spray_node.emitting = false
	add_child(_spray_node)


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
	var sweep := ramp

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var overcast := clampf(0.42 + 0.32 * approach + 0.18 * squall, 0.0, 1.0)

	for s in _sky:
		var node: MeshInstance3D = s.node
		var angle := slot_angle + float(s.lateral)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var churn := maxf(sin(ctx.time * 0.7 + float(s.phase)), 0.0) * 8.0
		var radius := float(s.radius) - 70.0 * sweep
		node.position = dir * radius + Vector3.UP * (float(s.base_y) + churn)
		node.rotation.y = slot_angle + float(s.yaw)
		node.scale = Vector3(
			float(s.scale_wide) * lerpf(1.0, 1.32, sweep),
			float(s.scale_up) * lerpf(1.0, 1.12, sweep),
			float(s.scale_depth))
		var opacity := sky_vis * float(s.opacity_mul) * lerpf(0.82, 0.98, approach) * lerpf(0.88, 1.0, sweep)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = s.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"crest_color", CREST_COLOR)
		mat.set_shader_parameter(&"mid_color", MID_COLOR)
		mat.set_shader_parameter(&"under_color", UNDER_COLOR)
		mat.set_shader_parameter(&"foam_turquoise", FOAM_TURQUOISE)
		mat.set_shader_parameter(&"foam_amber", FOAM_AMBER)
		mat.set_shader_parameter(&"overcast", overcast)
		mat.set_shader_parameter(&"opacity", opacity)
		mat.set_shader_parameter(&"flood_y", ctx.flood_level)

	var heading := ctx.heading
	heading.y = 0.0
	heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD

	_update_spray(ctx, heading, ramp, alt, squall, overcast)
	_update_steam(ctx, ramp)


func _update_spray(ctx: WeatherContext, heading: Vector3, ramp: float, alt: float, squall: float, overcast: float) -> void:
	var above := maxf(ctx.cam_pos.y - ctx.flood_level, 0.0)
	var near_sea := 1.0 - smoothstep(8.0, 20.0, above)
	var k := clampf(ramp * alt * near_sea * lerpf(0.55, 1.0, squall), 0.0, 1.0)
	var show := k > 0.01
	_spray_node.visible = show
	_spray_node.emitting = show
	if not show:
		return
	_spray_node.amount_ratio = clampf(k, 0.05, 1.0)
	_spray_node.speed_scale = lerpf(1.0, 1.6, squall)
	var p := Vector3(ctx.cam_pos.x, ctx.flood_level + SPRAY_Y, ctx.cam_pos.z)
	if _spray_node.is_inside_tree():
		_spray_node.global_position = p
	else:
		_spray_node.position = p
	_spray_proc.direction = heading
	_spray_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
	_spray_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
	_spray_mat.set_shader_parameter(&"opacity", clampf(0.85 * k, 0.0, 1.0))
	_spray_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
	_spray_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
	_spray_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
	_spray_mat.set_shader_parameter(&"overcast", overcast)


func _update_steam(ctx: WeatherContext, ramp: float) -> void:
	var weather := ctx.weather
	if not is_inside_tree() or weather == null or not is_instance_valid(weather) or ramp <= 0.01:
		_clear_steam()
		return
	var live := {}
	for node in get_tree().get_nodes_in_group(&"player"):
		if not (node is Player) or not is_instance_valid(node):
			continue
		var player := node as Player
		if not player.is_inside_tree():
			continue
		var id := player.get_instance_id()
		live[id] = true
		var emitter: GPUParticles3D = null
		var existing: Variant = _steam.get(id)
		if existing is Dictionary:
			var stored: Variant = (existing as Dictionary).get("node")
			if stored is GPUParticles3D and is_instance_valid(stored):
				emitter = stored as GPUParticles3D
		if emitter == null:
			emitter = _make_steam_emitter()
			add_child(emitter)
			_steam[id] = { player = player, node = emitter }
		emitter.global_position = player.global_position + Vector3.UP * 0.6
		emitter.emitting = weather.is_surge_scalding(player)
		emitter.visible = true
	for id: int in _steam.keys():
		if not live.has(id):
			_free_steam(id)
	if not _steam.is_empty():
		_steam_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
		_steam_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_steam_mat.set_shader_parameter(&"opacity", 1.0)
		_steam_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
		_steam_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		_steam_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)


func _make_steam_emitter() -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.name = &"SurgeScaldSteam"
	node.amount = STEAM_AMOUNT
	node.lifetime = 1.6
	node.local_coords = false
	node.process_material = _steam_proc
	node.draw_pass_1 = _steam_quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.emitting = false
	return node


func _free_steam(id: int) -> void:
	var entry: Variant = _steam.get(id)
	_steam.erase(id)
	if not (entry is Dictionary):
		return
	var stored: Variant = (entry as Dictionary).get("node")
	if not is_instance_valid(stored):
		return
	var node := stored as GPUParticles3D
	if node.get_parent() == self:
		remove_child(node)
	node.queue_free()


func _clear_steam() -> void:
	for id: int in _steam.keys():
		_free_steam(id)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	if ctx == null:
		return off
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	if ramp <= 0.0:
		return off
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.45 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.82, ramp)
	off.ambient_tint = Color(0.24, 0.50, 0.52)
	off.ambient_tint_weight = 0.32 * k
	off.ambient_energy_scale = lerpf(1.0, 0.88, ramp)
	off.cel_shadow_tint = Color(0.16, 0.40, 0.44)
	off.cel_highlight_tint = Color(0.60, 0.84, 0.82)
	off.cel_tint_weight = 0.35 * k
	off.fog_tint = Color(0.20, 0.46, 0.50)
	off.fog_tint_weight = 0.32 * k
	off.horizon_tint = Color(0.14, 0.42, 0.46)
	off.horizon_tint_weight = 0.45 * k
	return off
