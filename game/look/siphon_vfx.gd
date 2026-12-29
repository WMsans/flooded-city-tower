class_name SiphonVfx
extends Node3D
## Hybrid siphon fracture VFX: pooled homing chips/droplets, capped non-collectible tumbling crumbs, and authored mist sprites.

const MAX_HOMING := 72
const MAX_CRUMBS := 28
const INTAKE_LOCAL := Vector3(0.32, -0.26, -0.62)

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const SMOKE_TEX := preload("res://game/look/atmosphere/textures/smoke_puff_a.png")
const NOISE_TEX := preload("res://game/look/atmosphere/textures/cloud_noise_a.png")
const WATER_SPLASH_TEX := preload("res://game/look/siphon/textures/water_splash.png")
const WATER_STREAK_TEX := preload("res://game/look/siphon/textures/water_streak.png")
const WATER_DROP_TEX := preload("res://game/look/siphon/textures/water_drop.png")

var _player: Player
var _headless := false
var _rng := RandomNumberGenerator.new()
var _pool: Array[Dictionary] = []
var _crumbs: Array[Dictionary] = []
var _water_drop_mesh: QuadMesh
var _water_streak_mesh: QuadMesh
var _dust_fx: GPUParticles3D
var _splash_fx: GPUParticles3D


func _ready() -> void:
	_player = get_parent() as Player
	if DisplayServer.get_name() == "headless":
		_headless = true
		set_process(false)
		return
	_rng.randomize()
	_build_pool()
	_build_fx()


func _exit_tree() -> void:
	for entry in _pool:
		var node: MeshInstance3D = entry.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_pool.clear()
	for entry in _crumbs:
		var body: RigidBody3D = entry.get("body")
		if is_instance_valid(body):
			body.queue_free()
	_crumbs.clear()
	if is_instance_valid(_dust_fx):
		_dust_fx.queue_free()
	_dust_fx = null
	if is_instance_valid(_splash_fx):
		_splash_fx.queue_free()
	_splash_fx = null


func _build_pool() -> void:
	_water_drop_mesh = _make_water_mesh(WATER_DROP_TEX, Vector2(0.14, 0.14))
	_water_streak_mesh = _make_water_mesh(WATER_STREAK_TEX, Vector2(0.09, 0.26))
	for i in MAX_HOMING:
		var node := MeshInstance3D.new()
		node.top_level = true
		node.visible = false
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_pool.append({
			"node": node,
			"active": false,
			"age": 0.0,
			"pop_time": 0.0,
			"pull_time": 0.0,
			"pos": Vector3.ZERO,
			"pop_vel": Vector3.ZERO,
			"pop_end": Vector3.ZERO,
			"arc": Vector3.ZERO,
			"spin_axis": Vector3.UP,
			"spin_speed": 0.0,
			"base_scale": 1.0,
			"is_water": false,
		})


func _make_water_mesh(tex: Texture2D, size: Vector2) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.62, 0.86, 0.98, 0.88)
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = mat
	return quad


func _build_fx() -> void:
	_dust_fx = _make_particles(SMOKE_TEX, NOISE_TEX, Color(0.86, 0.86, 0.86), Color(1.0, 1.0, 1.0),
		Color(1.0, 0.98, 0.94), 0.5, 160, 0.55)
	_splash_fx = _make_particles(WATER_SPLASH_TEX, NOISE_TEX, Color(0.62, 0.82, 0.92), Color(0.92, 0.97, 1.0),
		Color(0.92, 0.98, 1.0), 0.55, 96, 0.5)


func _make_particles(puff_tex: Texture2D, noise_tex: Texture2D, base_col: Color, lit_col: Color,
		rim_col: Color, opacity: float, amount: int, lifetime: float) -> GPUParticles3D:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = 2
	mat.set_shader_parameter(&"puff_tex", puff_tex)
	mat.set_shader_parameter(&"noise_tex", noise_tex)
	mat.set_shader_parameter(&"use_instance_custom", 0.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"base_color", base_col)
	mat.set_shader_parameter(&"lit_color", lit_col)
	mat.set_shader_parameter(&"rim_color", rim_col)
	mat.set_shader_parameter(&"rim_strength", 0.2)
	mat.set_shader_parameter(&"opacity", opacity)
	mat.set_shader_parameter(&"erode_amount", 0.05)
	mat.set_shader_parameter(&"erode_strength", 0.55)
	mat.set_shader_parameter(&"soft_fade_dist", 0.4)
	mat.set_shader_parameter(&"near_fade_start", 0.35)
	mat.set_shader_parameter(&"near_fade_end", 0.85)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.1
	proc.gravity = Vector3(0.0, 0.35, 0.0)
	proc.damping_min = 1.5
	proc.damping_max = 2.5
	proc.scale_min = 0.8
	proc.scale_max = 1.3
	proc.color_ramp = _make_fade_ramp()

	var fx := GPUParticles3D.new()
	fx.amount = amount
	fx.lifetime = lifetime
	fx.local_coords = false
	fx.emitting = false
	fx.process_material = proc
	fx.draw_pass_1 = quad
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.top_level = true
	fx.visibility_aabb = AABB(Vector3(-64.0, -64.0, -64.0), Vector3(128.0, 128.0, 128.0))
	add_child(fx)
	return fx


func _make_fade_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(0.12, Color(1.0, 1.0, 1.0, 1.0))
	g.add_point(0.65, Color(1.0, 1.0, 1.0, 0.72))
	g.set_color(g.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


func _process(dt: float) -> void:
	if _headless or _player == null:
		return
	var camera := _player.camera
	if camera == null:
		return
	var target := camera.global_transform * INTAKE_LOCAL
	if is_instance_valid(_dust_fx):
		_dust_fx.global_position = camera.global_position
	if is_instance_valid(_splash_fx):
		_splash_fx.global_position = camera.global_position
	_step_homing(dt, target)
	_step_crumbs(dt)


func _step_homing(dt: float, target: Vector3) -> void:
	for entry in _pool:
		if not bool(entry.active):
			continue
		entry.age = float(entry.age) + dt
		var node: MeshInstance3D = entry.node
		if not is_instance_valid(node):
			entry.active = false
			continue
		var base_scale := float(entry.base_scale)
		var is_water := bool(entry.is_water)
		var pop_time := float(entry.pop_time)
		if float(entry.age) < pop_time:
			var pos: Vector3 = entry.pos
			var pop_vel: Vector3 = entry.pop_vel
			pos += pop_vel * dt
			pop_vel *= exp(-4.0 * dt)
			entry.pos = pos
			entry.pop_vel = pop_vel
			entry.pop_end = pos
			node.global_position = pos
			if not is_water:
				var pop_axis: Vector3 = entry.spin_axis
				node.rotate(pop_axis, float(entry.spin_speed) * dt)
			node.scale = Vector3.ONE * base_scale
			continue
		var u := clampf((float(entry.age) - pop_time) / maxf(float(entry.pull_time), 0.001), 0.0, 1.0)
		if u >= 1.0:
			node.visible = false
			entry.active = false
			continue
		var e := u * u
		var pop_end: Vector3 = entry.pop_end
		var arc: Vector3 = entry.arc
		var next_pos := pop_end.lerp(target, e) + arc * sin(u * PI) * (1.0 - u * 0.5)
		var motion := next_pos - node.global_position
		var s := 1.0 - smoothstep(0.75, 1.0, u)
		node.global_position = next_pos
		if is_water:
			var speed := motion.length() / maxf(dt, 0.0001)
			var stretch := clampf(1.0 + speed * 0.035, 1.0, 1.9)
			node.scale = Vector3(base_scale * s * 0.9, base_scale * s * stretch, base_scale * s)
		else:
			node.scale = Vector3.ONE * base_scale * s
			var spin_axis: Vector3 = entry.spin_axis
			node.rotate(spin_axis, float(entry.spin_speed) * dt)


func _step_crumbs(dt: float) -> void:
	for i in range(_crumbs.size() - 1, -1, -1):
		var entry: Dictionary = _crumbs[i]
		var body: RigidBody3D = entry.body
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			_crumbs.remove_at(i)
			continue
		entry.age = float(entry.age) + dt
		var remaining := float(entry.life) - float(entry.age)
		if remaining <= 0.0:
			body.queue_free()
			_crumbs.remove_at(i)
			continue
		if remaining < 0.25:
			var mesh_inst: MeshInstance3D = entry.mesh
			if is_instance_valid(mesh_inst):
				var f := clampf(remaining / 0.25, 0.0, 1.0)
				mesh_inst.scale = Vector3.ONE * float(entry.base_scale) * f


func _debris() -> TerrainDebris:
	if _player == null or _player.city == null:
		return null
	return _player.city.debris


func _spawn_homing(at: Vector3, normal: Vector3, material_id: int, variant: int, base_scale: float,
		is_water := false, water_streak := false) -> void:
	var entry: Dictionary = {}
	for e in _pool:
		if not bool(e.active):
			entry = e
			break
	if entry.is_empty():
		for e in _pool:
			if entry.is_empty() or float(e.age) > float(entry.age):
				entry = e
	if entry.is_empty():
		return
	var node: MeshInstance3D = entry.node
	if not is_instance_valid(node):
		return
	if is_water:
		node.mesh = _water_streak_mesh if water_streak else _water_drop_mesh
		node.material_override = null
	else:
		var debris := _debris()
		if debris == null:
			return
		node.mesh = debris.shard_mesh(variant)
		node.material_override = debris.shard_material(material_id)
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var cone := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if cone.length_squared() < 0.001:
		cone = Vector3.UP
	cone = cone.normalized() * _rng.randf_range(0.25, 0.75)
	var pop_vel := (n + cone).normalized() * (_rng.randf_range(2.2, 4.8) * (0.55 if is_water else 1.0))
	var pop_time := _rng.randf_range(0.06, 0.11)
	var dist := 0.0
	if _player != null and _player.camera != null:
		dist = at.distance_to(_player.camera.global_position)
	var total := clampf(0.28 + dist * 0.012 + _rng.randf_range(0.0, 0.08), 0.28, 0.46)
	var pull_time := maxf(total - pop_time, 0.16)
	var arc_dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if arc_dir.length_squared() < 0.001:
		arc_dir = Vector3.RIGHT
	var spin_axis := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if spin_axis.length_squared() < 0.001:
		spin_axis = Vector3.UP
	entry.active = true
	entry.age = 0.0
	entry.pop_time = pop_time
	entry.pull_time = pull_time
	entry.pos = at
	entry.pop_vel = pop_vel
	entry.pop_end = at
	entry.arc = arc_dir.normalized() * _rng.randf_range(0.12, 0.35)
	entry.spin_axis = spin_axis.normalized()
	entry.spin_speed = _rng.randf_range(6.0, 16.0) if not is_water else _rng.randf_range(1.0, 3.0)
	entry.base_scale = base_scale
	entry.is_water = is_water
	node.global_position = at
	node.scale = Vector3.ONE * base_scale
	node.visible = true


func _spawn_crumb(at: Vector3, normal: Vector3, material_id: int, variant: int) -> void:
	var debris := _debris()
	if debris == null:
		return
	while _crumbs.size() >= MAX_CRUMBS:
		var oldest: Dictionary = _crumbs.pop_front()
		var old_body: RigidBody3D = oldest.get("body")
		if is_instance_valid(old_body):
			old_body.queue_free()
	var s := _rng.randf_range(0.40, 0.65)
	var body := RigidBody3D.new()
	body.top_level = true
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.8
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = debris.shard_mesh(variant)
	mesh_inst.material_override = debris.shard_material(material_id)
	mesh_inst.scale = Vector3.ONE * s
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_inst)
	var col := CollisionShape3D.new()
	var shape := debris.shard_shape(variant).duplicate() as ConvexPolygonShape3D
	var points := PackedVector3Array()
	for point: Vector3 in shape.points:
		points.append(point * s)
	shape.points = points
	col.shape = shape
	body.add_child(col)
	add_child(body)
	body.global_position = at
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var spread := Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(0.2, 0.8), _rng.randf_range(-0.7, 0.7))
	body.linear_velocity = (n + spread).normalized() * _rng.randf_range(3.5, 6.0)
	body.angular_velocity = Vector3(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-10.0, 10.0), _rng.randf_range(-10.0, 10.0))
	_crumbs.append({
		"body": body,
		"mesh": mesh_inst,
		"age": 0.0,
		"life": _rng.randf_range(1.1, 1.7),
		"base_scale": s,
	})


func _emit_puff(fx: GPUParticles3D, at: Vector3, tint: Color, scale_mult := 1.0) -> void:
	if not is_instance_valid(fx):
		return
	var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.15, 0.9), _rng.randf_range(-1.0, 1.0))
	if dir.length_squared() < 0.001:
		dir = Vector3.UP
	var vel := dir.normalized() * _rng.randf_range(0.45, 1.35) + Vector3.UP * 0.3
	var size := _rng.randf_range(0.28, 0.55) * scale_mult
	var origin := at + dir.normalized() * _rng.randf_range(0.0, 0.18 * scale_mult)
	var color := Color(tint.r, tint.g, tint.b, 0.82)
	var xform := Transform3D(Basis().scaled(Vector3.ONE * size), origin)
	var custom := Color(_rng.randf(), 0.0, 0.0, 1.0)
	fx.emit_particle(xform, vel, color, custom,
		GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY
		| GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM)


func _dust_tint(color: Color) -> Color:
	return color.lerp(Color(0.82, 0.80, 0.76), 0.35).lightened(0.12)


func _weighted_pick(mats: Array, total: float) -> int:
	var roll := _rng.randf() * total
	for entry: Array in mats:
		roll -= float(entry[1])
		if roll <= 0.0:
			return int(entry[0])
	return int(mats[mats.size() - 1][0])


func emit_carve(at: Vector3, normal: Vector3, removed: Dictionary, radius: float) -> void:
	if _headless:
		return
	var debris := _debris()
	if debris == null:
		return
	var mats: Array = []
	var total := 0.0
	var dominant := -1
	var max_vol := -1.0
	for key: Variant in removed:
		var vol := float(removed[key])
		if vol <= 0.0:
			continue
		var mat_id := int(key)
		mats.append([mat_id, vol])
		total += vol
		if vol > max_vol:
			max_vol = vol
			dominant = mat_id
	if mats.is_empty():
		return
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var spread := minf(radius * 0.65, 2.2)
	var size_boost := clampf(1.0 + (radius - 1.0) * 0.08, 0.85, 1.35)
	var chip_count := clampi(roundi(3.0 + radius * 2.4), 4, 14)
	for _i in chip_count:
		var mat_id := _weighted_pick(mats, total)
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, spread * 0.55) + n * _rng.randf_range(0.0, spread * 0.3)
		var scale_factor := _rng.randf_range(0.35, 0.70) * size_boost
		_spawn_homing(pos, n, mat_id, _rng.randi_range(0, 9), scale_factor)
	var crumb_count := clampi(roundi(1.0 + radius * 0.65), 1, 4)
	for _i in crumb_count:
		var mat_id := _weighted_pick(mats, total)
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, spread * 0.5) + n * _rng.randf_range(0.0, spread * 0.25)
		_spawn_crumb(pos, n, mat_id, _rng.randi_range(0, 9))
	var dust_tint := _dust_tint(debris.material_color(dominant))
	for _i in _rng.randi_range(4, 8):
		_emit_puff(_dust_fx, at + n * 0.12, dust_tint, 1.0 + clampf(radius * 0.08, 0.0, 0.6))


func emit_debris_collect(at: Vector3, material_id: int, value: int) -> void:
	if _headless:
		return
	var debris := _debris()
	if debris == null:
		return
	var n := Vector3(_rng.randf_range(-0.5, 0.5), 1.0, _rng.randf_range(-0.5, 0.5)).normalized()
	var count := clampi(2 + value, 3, 6)
	for _i in count:
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.5, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, 0.35)
		_spawn_homing(pos, n, material_id, _rng.randi_range(0, 9), _rng.randf_range(0.35, 0.65))
	var tint := _dust_tint(debris.material_color(material_id))
	for _i in _rng.randi_range(3, 4):
		_emit_puff(_dust_fx, at + Vector3.UP * 0.08, tint, 0.9)


func emit_debris_loosen(at: Vector3, material_id: int) -> void:
	if _headless:
		return
	var debris := _debris()
	if debris == null:
		return
	var n := Vector3(_rng.randf_range(-0.4, 0.4), 1.0, _rng.randf_range(-0.4, 0.4)).normalized()
	for _i in _rng.randi_range(2, 3):
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.0, 0.8), _rng.randf_range(-1.0, 1.0)).normalized()
		_spawn_crumb(at + dir * _rng.randf_range(0.0, 0.3), n, material_id, _rng.randi_range(0, 9))
	var tint := Color(0.74, 0.90, 1.0, 0.85)
	for _i in _rng.randi_range(3, 4):
		_emit_puff(_splash_fx, at + Vector3.UP * 0.05, tint, 0.85)


func emit_water_siphon(at: Vector3, radius: float) -> void:
	if _headless:
		return
	var count := clampi(roundi(5.0 + radius * 1.5), 6, 10)
	var spread := minf(radius * 0.55, 1.5)
	for _i in count:
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.15, 0.35), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, spread)
		_spawn_homing(pos, Vector3.UP, Mat.WATER, 0, _rng.randf_range(0.7, 1.15), true, _rng.randf() < 0.55)
	var tint := Color(0.74, 0.90, 1.0, 0.85)
	for _i in _rng.randi_range(4, 6):
		_emit_puff(_splash_fx, at + Vector3.UP * 0.04, tint, 0.9)
