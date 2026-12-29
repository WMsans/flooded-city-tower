class_name RainFront
extends WeatherFrontPiece
## Downpour front: advancing nimbus deck + horizon rain curtain, with reusable local rain and splash FX.

const CLOUD_SHADER := preload("res://game/look/weather/shaders/cloud_puff.gdshader")
const RAIN_CURTAIN_SHADER := preload("res://game/look/weather/shaders/rain_curtain.gdshader")

const SLOT_RADIUS := 2500.0
const OVERHEAD_RADIUS := 360.0
const CURTAIN_HEIGHT := 620.0
const CURTAIN_ARC := deg_to_rad(46.0)
const CURTAIN_COLS := 32
const DECK_COUNT := 5

const LIT_COLOR := Color(0.62, 0.68, 0.80)
const MID_COLOR := Color(0.40, 0.47, 0.60)
const SHADOW_COLOR := Color(0.20, 0.25, 0.36)
const RIM_COLOR := Color(0.56, 0.64, 0.78)


## Self-contained local rain streaks + splash rings. Reused by ThunderFront (Task 6).
## update_state(ctx, intensity) accepts an intensity in 0..1 that scales both
## emission/opacity and splash spawn visibility; RainFront passes
## ctx.ramp * ctx.altitude_visual * lerpf(0.55, 1.0, ctx.squall_intensity).
class LocalRain extends Node3D:
	const STREAK_SHADER := preload("res://game/look/weather/shaders/rain_streak.gdshader")
	const SPLASH_SHADER := preload("res://game/look/weather/shaders/rain_splash.gdshader")

	const STREAK_AMOUNT := 420
	const STREAK_BOX := Vector3(14.0, 9.0, 14.0)
	const SPLASH_COUNT := 32
	const SPLASH_TICK := 1.0 / 14.0
	const SPLASH_LIFE := 0.45
	const SPLASH_RADIUS := 13.0

	var _built := false
	var _streaks: GPUParticles3D
	var _streak_proc: ParticleProcessMaterial
	var _streak_mat: ShaderMaterial
	var _splash_node: MultiMeshInstance3D
	var _splash_mm: MultiMesh
	var _splash_mat: ShaderMaterial
	var _rings: Array[Dictionary] = []
	var _ring_cursor := 0
	var _splash_accum := 0.0
	var _rng := RandomNumberGenerator.new()


	func _ready() -> void:
		_build()


	func update_state(ctx: WeatherContext, intensity: float) -> void:
		if ctx == null:
			return
		if not _built:
			_build()
		var k := clampf(intensity, 0.0, 1.0)
		var show := k > 0.01
		var dt := clampf(ctx.dt, 0.0, 0.1)

		var heading := ctx.heading
		heading.y = 0.0
		heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
		var fall := Vector3(heading.x * 0.38, -1.0, heading.z * 0.38).normalized()

		_streaks.visible = show
		_streaks.emitting = show
		if show:
			_streaks.amount_ratio = clampf(k, 0.05, 1.0)
			if _streaks.is_inside_tree():
				_streaks.global_position = ctx.cam_pos
			else:
				_streaks.position = ctx.cam_pos
		_streak_proc.direction = fall
		_streak_mat.set_shader_parameter(&"wind_dir", fall)
		_streak_mat.set_shader_parameter(&"opacity", clampf(k * 0.95, 0.0, 1.0))
		_streak_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_streak_mat.set_shader_parameter(&"cam_pos", ctx.cam_pos)
		_streak_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
		_streak_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		_streak_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
		_push_shelter(_streak_mat, ctx)

		_splash_mat.set_shader_parameter(&"opacity", clampf(k, 0.0, 1.0))
		_splash_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_splash_mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
		_splash_mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		_splash_mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)
		if show:
			_splash_accum += dt
			while _splash_accum >= SPLASH_TICK:
				_splash_accum -= SPLASH_TICK
				_spawn_splash_tick(ctx)
		else:
			_splash_accum = 0.0
		_age_rings(dt)
		_splash_node.visible = show or _any_ring_active()


	func _build() -> void:
		if _built:
			return
		_built = true
		_rng.seed = hash(["generic_local_rain_splash"])

		_streak_proc = ParticleProcessMaterial.new()
		_streak_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		_streak_proc.emission_box_extents = STREAK_BOX
		_streak_proc.gravity = Vector3.ZERO
		_streak_proc.direction = Vector3.DOWN
		_streak_proc.spread = 0.0
		_streak_proc.initial_velocity_min = 19.0
		_streak_proc.initial_velocity_max = 25.0
		_streak_mat = ShaderMaterial.new()
		_streak_mat.shader = STREAK_SHADER
		_streak_mat.render_priority = 1
		_streak_mat.set_shader_parameter(&"streak_width", 0.045)
		_streak_mat.set_shader_parameter(&"streak_length", 1.75)
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		quad.material = _streak_mat
		_streaks = GPUParticles3D.new()
		_streaks.name = &"RainStreaks"
		_streaks.amount = STREAK_AMOUNT
		_streaks.lifetime = 1.1
		_streaks.local_coords = false
		_streaks.process_material = _streak_proc
		_streaks.draw_pass_1 = quad
		_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_streaks.visible = false
		_streaks.emitting = false
		add_child(_streaks)

		_splash_mat = ShaderMaterial.new()
		_splash_mat.shader = SPLASH_SHADER
		_splash_mat.render_priority = 1
		var ring_mesh := _make_ring_mesh()
		ring_mesh.surface_set_material(0, _splash_mat)
		_splash_mm = MultiMesh.new()
		_splash_mm.transform_format = MultiMesh.TRANSFORM_3D
		_splash_mm.use_colors = true
		_splash_mm.mesh = ring_mesh
		_splash_mm.instance_count = SPLASH_COUNT
		_splash_node = MultiMeshInstance3D.new()
		_splash_node.name = &"RainSplashes"
		_splash_node.multimesh = _splash_mm
		_splash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_splash_node.top_level = true
		add_child(_splash_node)
		for i in SPLASH_COUNT:
			_rings.append({active = false, age = 0.0, pos = Vector3.ZERO})
			_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))


	func _push_shelter(mat: ShaderMaterial, ctx: WeatherContext) -> void:
		if ctx.shelter == null:
			return
		if ctx.shelter.roof_height_tex != null:
			mat.set_shader_parameter(&"roof_height_tex", ctx.shelter.roof_height_tex)
		mat.set_shader_parameter(&"grid_origin_xz", ctx.shelter.grid_origin_xz)
		mat.set_shader_parameter(&"grid_span", ctx.shelter.grid_span)


	func _spawn_splash_tick(ctx: WeatherContext) -> void:
		var count := 3 if _rng.randf() < 0.5 else 4
		for _i in count:
			var angle := _rng.randf() * TAU
			var dist := sqrt(_rng.randf()) * SPLASH_RADIUS
			var x := ctx.cam_pos.x + sin(angle) * dist
			var z := ctx.cam_pos.z + cos(angle) * dist
			if ctx.city != null and ctx.city.world != null:
				var from_y := maxf(ctx.cam_pos.y, ctx.flood_level) + 30.0
				var from := Vector3(x, from_y, z)
				var max_d := from_y - ctx.flood_level + 0.5
				var hit: Dictionary = ctx.city.world.raycast(from, Vector3.DOWN, max_d)
				if hit.is_empty():
					_spawn_ring(Vector3(x, ctx.flood_level + 0.03, z))
				else:
					var n: Vector3 = hit.get("normal", Vector3.UP)
					if n.y > 0.35:
						var pos: Vector3 = hit.position
						_spawn_ring(Vector3(pos.x, maxf(pos.y, ctx.flood_level) + 0.03, pos.z))
			else:
				_spawn_ring(Vector3(x, ctx.flood_level + 0.03, z))


	func _spawn_ring(pos: Vector3) -> void:
		var idx := -1
		for i in SPLASH_COUNT:
			var j := (_ring_cursor + i) % SPLASH_COUNT
			if not bool(_rings[j].active):
				idx = j
				break
		if idx < 0:
			idx = _ring_cursor
		_ring_cursor = (idx + 1) % SPLASH_COUNT
		var r: Dictionary = _rings[idx]
		r.active = true
		r.age = 0.0
		r.pos = pos
		_splash_mm.set_instance_transform(idx, Transform3D(Basis().scaled(Vector3(0.9, 1.0, 0.9)), pos))
		_splash_mm.set_instance_color(idx, Color(1.0, 1.0, 1.0, 1.0))


	func _age_rings(dt: float) -> void:
		for i in SPLASH_COUNT:
			var r: Dictionary = _rings[i]
			if not bool(r.active):
				continue
			r.age = float(r.age) + dt
			var age := float(r.age)
			if age >= SPLASH_LIFE:
				r.active = false
				_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
				_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
				continue
			var frac := age / SPLASH_LIFE
			var scale := lerpf(0.85, 1.35, frac)
			_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(scale, 1.0, scale)), r.pos))
			_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 1.0 - frac))


	func _any_ring_active() -> bool:
		for r in _rings:
			if bool(r.active):
				return true
		return false


	func _make_ring_mesh() -> ArrayMesh:
		var verts := PackedVector3Array([
			Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5),
			Vector3(-0.5, 0.0, 0.5), Vector3(0.5, 0.0, 0.5),
		])
		var normals := PackedVector3Array([
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
		])
		var uvs := PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(1.0, 0.0),
			Vector2(0.0, 1.0), Vector2(1.0, 1.0),
		])
		var colors := PackedColorArray([
			Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE,
		])
		var indices := PackedInt32Array([0, 1, 2, 2, 1, 3])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Attach a ready-to-use local rain rig to `parent`; returns it for per-frame updates.
static func attach_local_rain(parent: Node3D) -> LocalRain:
	var rain := LocalRain.new()
	rain.name = &"LocalRain"
	parent.add_child(rain)
	return rain


var _built := false
var _deck: Array[Dictionary] = []
var _curtain: MeshInstance3D
var _curtain_mat: ShaderMaterial
var _local: LocalRain


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["rain_front", DECK_COUNT])
	for i in DECK_COUNT:
		var width := rng.randf_range(460.0, 640.0)
		var height := rng.randf_range(95.0, 140.0)
		var lobes := rng.randi_range(7, 9)
		var mesh := CloudMeshes.make_cumulus_cluster(100 + i, lobes, width, height)
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "Nimbus%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_deck.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.16, 0.16, float(i) / float(DECK_COUNT - 1)),
			overhead_angle = TAU * float(i) / float(DECK_COUNT) + 0.35,
			radius_mul = rng.randf_range(0.94, 1.14),
			height_offset = rng.randf_range(0.0, 150.0),
			scale_wide = rng.randf_range(1.0, 1.35),
			scale_flat = rng.randf_range(0.58, 0.74),
		})

	var curtain_mesh := CloudMeshes.make_horizon_arc_curtain(SLOT_RADIUS, CURTAIN_ARC, CURTAIN_HEIGHT, CURTAIN_COLS)
	_curtain_mat = ShaderMaterial.new()
	_curtain_mat.shader = RAIN_CURTAIN_SHADER
	_curtain_mat.render_priority = -8
	_curtain = MeshInstance3D.new()
	_curtain.name = &"RainCurtain"
	_curtain.mesh = curtain_mesh
	_curtain.material_override = _curtain_mat
	_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curtain)

	_local = attach_local_rain(self)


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
	var advance := smoothstep(0.55, 1.0, approach)
	var sky_vis := smoothstep(0.0, 0.30, approach)
	var squall := clampf(ctx.squall_intensity, 0.0, 1.0)

	var wind_dir := slot_direction(ctx.upwind_dir)
	wind_dir.y = 0.0
	wind_dir = wind_dir.normalized() if wind_dir.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(wind_dir.x, wind_dir.z)
	var overcast := clampf(0.45 + 0.35 * approach + 0.15 * squall, 0.0, 1.0)

	for d in _deck:
		var node: MeshInstance3D = d.node
		var angle := lerp_angle(slot_angle + float(d.lateral), float(d.overhead_angle), advance)
		var radius := lerpf(SLOT_RADIUS * float(d.radius_mul), OVERHEAD_RADIUS * float(d.radius_mul), advance)
		var height := lerpf(520.0 + float(d.height_offset), 680.0 + float(d.height_offset) * 0.35, advance)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		node.position = dir * radius + Vector3.UP * height
		node.rotation.y = slot_angle + advance * 0.6
		var wide := lerpf(1.0, 1.85, advance) * float(d.scale_wide)
		node.scale = Vector3(wide, float(d.scale_flat), wide)
		var opacity := sky_vis * lerpf(0.78, 0.98, approach)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = d.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"lit_color", LIT_COLOR)
		mat.set_shader_parameter(&"mid_color", MID_COLOR)
		mat.set_shader_parameter(&"shadow_color", SHADOW_COLOR)
		mat.set_shader_parameter(&"rim_color", RIM_COLOR)
		mat.set_shader_parameter(&"overcast", overcast)
		mat.set_shader_parameter(&"opacity", opacity)

	var curtain_opacity := sky_vis * (1.0 - advance) * lerpf(0.72, 1.0, squall)
	_curtain.visible = curtain_opacity >= 0.02
	if _curtain.visible:
		_curtain.rotation.y = slot_angle
		apply_sky_common(_curtain_mat, ctx)
		_curtain_mat.set_shader_parameter(&"opacity", curtain_opacity)
		_curtain_mat.set_shader_parameter(&"flood_y", ctx.flood_level)

	var fx := clampf(ctx.ramp, 0.0, 1.0) * clampf(ctx.altitude_visual, 0.0, 1.0) \
		* lerpf(0.55, 1.0, squall)
	if _local != null:
		_local.update_state(ctx, fx)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.65 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.72, ramp)
	off.ambient_tint = Color(0.62, 0.70, 0.82)
	off.ambient_tint_weight = 0.35 * k
	off.ambient_energy_scale = lerpf(1.0, 0.88, ramp)
	off.cel_shadow_tint = Color(0.58, 0.66, 0.80)
	off.cel_highlight_tint = Color(0.78, 0.84, 0.94)
	off.cel_tint_weight = 0.30 * k
	off.fog_tint = Color(0.68, 0.75, 0.84)
	off.fog_tint_weight = 0.25 * k
	off.horizon_tint = Color(0.56, 0.64, 0.76)
	off.horizon_tint_weight = 0.30 * k
	return off
