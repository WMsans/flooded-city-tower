class_name SiphonVfx
extends Node3D
## Hybrid siphon fracture VFX: pooled homing chips/water globs, capped non-collectible tumbling crumbs,
## pooled MultiMesh dust/seafoam puffs, and flood surface splash.

const MAX_HOMING := 120
const MAX_CRUMBS := 28
const MAX_DUST := 96
const MAX_SPLASH := 72
const WATER_GLOB_VARIANTS := 3
const INTAKE_LOCAL := Vector3(0.32, -0.26, -0.62)

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const WATER_GLOB_SHADER := preload("res://game/look/siphon/water_glob.gdshader")
const BILLOW_TEX := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const WISP_TEX := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const CURL_TEX := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

var _player: Player
var _headless := false
var _rng := RandomNumberGenerator.new()
var _pool: Array[Dictionary] = []
var _crumbs: Array[Dictionary] = []
var _water_glob_meshes: Array[ArrayMesh] = []
var _water_glob_mat: ShaderMaterial
var _harmful_water := false

var _dust_node: MultiMeshInstance3D
var _dust_mm: MultiMesh
var _dust_mat: ShaderMaterial
var _dust_puffs: Array[Dictionary] = []
var _dust_cursor := 0

var _splash_node: MultiMeshInstance3D
var _splash_mm: MultiMesh
var _splash_mat: ShaderMaterial
var _splash_puffs: Array[Dictionary] = []
var _splash_cursor := 0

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
	for mm_node in [_dust_node, _splash_node]:
		if is_instance_valid(mm_node):
			mm_node.queue_free()
	_dust_node = null
	_splash_node = null
	_dust_puffs.clear()
	_splash_puffs.clear()


func _build_pool() -> void:
	_water_glob_mat = ShaderMaterial.new()
	_water_glob_mat.shader = WATER_GLOB_SHADER
	_water_glob_mat.render_priority = 1
	_apply_water_palette(false)

	_water_glob_meshes.clear()
	for i in WATER_GLOB_VARIANTS:
		_water_glob_meshes.append(_make_water_glob_mesh(i))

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
			"rot_basis": Basis.IDENTITY,
			"spin_axis": Vector3.UP,
			"spin_speed": 0.0,
			"base_scale": 1.0,
			"is_water": false,
			"min_y": -1e9,
		})


func _apply_water_palette(harmful: bool) -> void:
	if _water_glob_mat == null:
		return
	if harmful:
		_water_glob_mat.set_shader_parameter(&"deep_color", Color(0.08, 0.07, 0.24))
		_water_glob_mat.set_shader_parameter(&"body_color", Color(0.24, 0.22, 0.56))
		_water_glob_mat.set_shader_parameter(&"rim_color", Color(0.76, 0.72, 1.0))
	else:
		_water_glob_mat.set_shader_parameter(&"deep_color", Color(0.07, 0.34, 0.48))
		_water_glob_mat.set_shader_parameter(&"body_color", Color(0.22, 0.68, 0.82))
		_water_glob_mat.set_shader_parameter(&"rim_color", Color(0.86, 0.97, 1.0))

static func _make_water_glob_mesh(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["siphon_water_glob", variant])
	var sphere := SphereMesh.new()
	sphere.radial_segments = 10
	sphere.rings = 6
	sphere.radius = 0.18
	sphere.height = 0.36
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var aspect := Vector3(rng.randf_range(0.88, 1.12), rng.randf_range(1.02, 1.18), rng.randf_range(0.88, 1.12))
	var moved := {}
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		if not moved.has(key):
			var v := verts[i]
			# Subtle teardrop taper: fuller nose (+Y, leading edge) and slimmer tail (-Y, trailing edge).
			var h := clampf(v.y / 0.18, -1.0, 1.0)
			var taper := lerpf(0.62, 1.08, smoothstep(-1.0, 0.35, h))
			var jitter := Vector3(rng.randf_range(-0.016, 0.016), rng.randf_range(-0.012, 0.012), rng.randf_range(-0.016, 0.016))
			v = Vector3(v.x * taper, v.y, v.z * taper) * aspect + jitter
			moved[key] = v
		verts[i] = moved[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.add_vertex(verts[i])
	st.index()
	st.generate_normals()
	return st.commit()


func _build_fx() -> void:
	_dust_mat = _make_mist_material(Color(0.78, 0.77, 0.74), Color(1.0, 0.99, 0.96),
		Color(1.0, 0.98, 0.94), 0.72, 0.18, 0.15, 0.45, 0.55)
	_dust_mm = _make_quad_multimesh(_dust_mat, MAX_DUST)
	_dust_node = _make_multimesh_node(&"SiphonDustPuffs", _dust_mm)
	_dust_puffs = _init_puff_pool(MAX_DUST, _dust_mm)

	_splash_mat = _make_mist_material(Color(0.56, 0.84, 0.94), Color(0.94, 0.99, 1.0),
		Color(0.96, 1.0, 1.0), 0.78, 0.16, 0.12, 0.38, 0.85)
	_splash_mm = _make_quad_multimesh(_splash_mat, MAX_SPLASH)
	_splash_node = _make_multimesh_node(&"SiphonSplashPuffs", _splash_mm)
	_splash_puffs = _init_puff_pool(MAX_SPLASH, _splash_mm)

func _make_mist_material(base_col: Color, lit_col: Color, rim_col: Color,
		opacity: float, soft_fade: float, near_start: float, near_end: float,
		spin: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = 2
	mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	mat.set_shader_parameter(&"envelope_power", 1.55)
	mat.set_shader_parameter(&"noise_tex", BILLOW_TEX)
	mat.set_shader_parameter(&"detail_tex", WISP_TEX)
	mat.set_shader_parameter(&"curl_tex", CURL_TEX)
	mat.set_shader_parameter(&"warp_strength", 0.085)
	mat.set_shader_parameter(&"use_instance_custom", 1.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"base_color", base_col)
	mat.set_shader_parameter(&"lit_color", lit_col)
	mat.set_shader_parameter(&"rim_color", rim_col)
	mat.set_shader_parameter(&"rim_strength", 0.24)
	mat.set_shader_parameter(&"opacity", opacity)
	mat.set_shader_parameter(&"erode_amount", 0.02)
	mat.set_shader_parameter(&"erode_strength", 0.38)
	mat.set_shader_parameter(&"erode_softness", 0.38)
	mat.set_shader_parameter(&"rotate_by_phase", TAU)
	mat.set_shader_parameter(&"spin_speed", spin)
	mat.set_shader_parameter(&"soft_fade_dist", soft_fade)
	mat.set_shader_parameter(&"near_fade_start", near_start)
	mat.set_shader_parameter(&"near_fade_end", near_end)
	mat.set_shader_parameter(&"flood_y", -1000000.0)
	mat.set_shader_parameter(&"water_fade_dist", 0.0)
	return mat


func _make_quad_multimesh(mat: ShaderMaterial, count: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	return mm


func _make_multimesh_node(node_name: StringName, mm: MultiMesh) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.top_level = true
	node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	return node


func _init_puff_pool(count: int, mm: MultiMesh) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for i in count:
		pool.append({
			"active": false,
			"age": 0.0,
			"life": 0.5,
			"pos": Vector3.ZERO,
			"vel": Vector3.ZERO,
			"gravity": 0.0,
			"damping": 2.5,
			"start_scale": 0.8,
			"end_scale": 1.6,
			"color": Color.WHITE,
			"phase": 0.0,
			"tint_mix": 0.0,
		})
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
		mm.set_instance_custom_data(i, Color(0.0, 1.0, 0.0, 0.0))
	return pool


func _process(dt: float) -> void:
	if _headless or _player == null:
		return
	var camera := _player.camera
	if camera == null:
		return
	var cam_pos := camera.global_position
	var cull_box := AABB(cam_pos - Vector3.ONE * 64.0, Vector3.ONE * 128.0)
	if is_instance_valid(_dust_node):
		_dust_node.custom_aabb = cull_box
	if is_instance_valid(_splash_node):
		_splash_node.custom_aabb = cull_box

	if _player.city != null and _player.city.flood != null:
		var flood := _player.city.flood
		if flood.harmful != _harmful_water:
			_harmful_water = flood.harmful
			_apply_water_palette(_harmful_water)
		if _splash_mat != null:
			var submerged := cam_pos.y <= flood.level + 0.02
			_splash_mat.set_shader_parameter(&"flood_y", -1000000.0 if submerged else flood.level - 0.06)
			_splash_mat.set_shader_parameter(&"water_fade_dist", 0.0 if submerged else 0.14)

	var target := camera.global_transform * INTAKE_LOCAL
	_step_homing(dt, target)
	_step_crumbs(dt)
	_step_puffs(dt, _dust_puffs, _dust_mm, _dust_node)
	_step_puffs(dt, _splash_puffs, _splash_mm, _splash_node)


static func _basis_align_y(dir: Vector3) -> Basis:
	var up := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.RIGHT if absf(up.y) > 0.95 else Vector3.UP
	var x := ref.cross(up).normalized()
	var z := x.cross(up).normalized()
	return Basis(x, up, z)


func _step_homing(dt: float, target: Vector3) -> void:
	var safe_dt := maxf(dt, 0.0001)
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
		var min_y := float(entry.min_y)

		if float(entry.age) < pop_time:
			var pos: Vector3 = entry.pos
			var pop_vel: Vector3 = entry.pop_vel
			pos += pop_vel * dt
			if pos.y < min_y:
				pos.y = min_y
			pop_vel *= exp(-3.6 * dt)
			entry.pos = pos
			entry.pop_vel = pop_vel
			entry.pop_end = pos
			node.global_position = pos
			if is_water:
				var speed := pop_vel.length()
				var stretch := clampf(1.05 + speed * 0.08, 1.05, 1.75)
				var width := clampf(1.0 / sqrt(stretch), 0.72, 1.0)
				node.global_basis = _basis_align_y(pop_vel).scaled_local(
					Vector3(base_scale * width, base_scale * stretch, base_scale * width))
			else:
				var rot_b: Basis = entry.rot_basis
				rot_b = rot_b.rotated(entry.spin_axis as Vector3, float(entry.spin_speed) * dt).orthonormalized()
				entry.rot_basis = rot_b
				node.global_basis = rot_b.scaled_local(Vector3.ONE * base_scale)
			continue

		var u := clampf((float(entry.age) - pop_time) / maxf(float(entry.pull_time), 0.001), 0.0, 1.0)
		if u >= 1.0:
			node.visible = false
			entry.active = false
			continue
		var e := u * u
		var pop_end: Vector3 = entry.pop_end
		var arc: Vector3 = entry.arc
		var next_pos := pop_end.lerp(target, e) + arc * sin(u * PI) * (1.0 - u * 0.45)
		if next_pos.y < min_y:
			next_pos.y = min_y
		var motion := next_pos - node.global_position
		var s := maxf(1.0 - smoothstep(0.78, 1.0, u), 0.02)
		node.global_position = next_pos
		if is_water:
			var speed := motion.length() / safe_dt
			var stretch := clampf(1.08 + speed * 0.065, 1.08, 2.35)
			var width := clampf(1.0 / sqrt(stretch), 0.68, 1.0)
			var dir := motion if motion.length_squared() > 1e-6 else (target - next_pos)
			node.global_basis = _basis_align_y(dir).scaled_local(
				Vector3(base_scale * s * width, base_scale * s * stretch, base_scale * s * width))
		else:
			var rot_b: Basis = entry.rot_basis
			rot_b = rot_b.rotated(entry.spin_axis as Vector3, float(entry.spin_speed) * dt).orthonormalized()
			entry.rot_basis = rot_b
			node.global_basis = rot_b.scaled_local(Vector3.ONE * maxf(base_scale * s, 0.01))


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
				var f := maxf(clampf(remaining / 0.25, 0.0, 1.0), 0.02)
				mesh_inst.scale = Vector3.ONE * float(entry.base_scale) * f


func _step_puffs(dt: float, pool: Array[Dictionary], mm: MultiMesh, mm_node: MultiMeshInstance3D) -> void:
	if mm == null or not is_instance_valid(mm_node):
		return
	var any_active := false
	for i in pool.size():
		var p: Dictionary = pool[i]
		if not bool(p.active):
			continue
		p.age = float(p.age) + dt
		var life := maxf(float(p.life), 0.001)
		var t := float(p.age) / life
		if t >= 1.0:
			p.active = false
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
			mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
			mm.set_instance_custom_data(i, Color(0.0, 1.0, 0.0, 0.0))
			continue
		any_active = true
		var vel: Vector3 = p.vel
		vel.y += float(p.gravity) * dt
		vel *= exp(-float(p.damping) * dt)
		var pos: Vector3 = (p.pos as Vector3) + vel * dt
		p.vel = vel
		p.pos = pos
		var grow := 1.0 - pow(1.0 - t, 2.0)
		var scale := lerpf(float(p.start_scale), float(p.end_scale), grow)
		var alpha := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.50, 1.0, t))
		var erosion := smoothstep(0.18, 1.0, t)
		var col: Color = p.color
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), pos))
		mm.set_instance_color(i, Color(col.r, col.g, col.b, 1.0))
		mm.set_instance_custom_data(i, Color(float(p.phase), erosion, float(p.tint_mix), alpha))
	mm_node.visible = any_active


func _debris() -> TerrainDebris:
	if _player == null or _player.city == null:
		return null
	return _player.city.debris


func _spawn_homing(at: Vector3, normal: Vector3, material_id: int, variant: int, base_scale: float,
		is_water := false, min_y := -1e9) -> void:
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
		node.mesh = _water_glob_meshes[posmod(variant, _water_glob_meshes.size())]
		node.material_override = _water_glob_mat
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
	if is_water and min_y > -1e6:
		cone.y = absf(cone.y) * 0.65
	cone = cone.normalized() * _rng.randf_range(0.25, 0.75)
	var pop_vel := (n + cone).normalized() * (_rng.randf_range(2.4, 4.4) if is_water else _rng.randf_range(2.4, 5.0))
	var pop_time := _rng.randf_range(0.06, 0.11)
	var dist := 0.0
	if _player != null and _player.camera != null:
		dist = at.distance_to(_player.camera.global_position)
	var total := clampf(0.28 + dist * 0.012 + _rng.randf_range(0.0, 0.08), 0.28, 0.46)
	var pull_time := maxf(total - pop_time, 0.16)
	var arc_dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if arc_dir.length_squared() < 0.001:
		arc_dir = Vector3.RIGHT
	if is_water and min_y > -1e6:
		arc_dir.y = _rng.randf_range(0.35, 1.0)
	var spin_axis := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if spin_axis.length_squared() < 0.001:
		spin_axis = Vector3.UP
	var init_rot := Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU))
	entry.active = true
	entry.age = 0.0
	entry.pop_time = pop_time
	entry.pull_time = pull_time
	entry.pos = at
	entry.pop_vel = pop_vel
	entry.pop_end = at
	entry.arc = arc_dir.normalized() * _rng.randf_range(0.14, 0.38)
	entry.rot_basis = init_rot
	entry.spin_axis = spin_axis.normalized()
	entry.spin_speed = _rng.randf_range(6.0, 15.0)
	entry.base_scale = base_scale
	entry.is_water = is_water
	entry.min_y = min_y
	node.global_position = at
	if is_water:
		node.global_basis = _basis_align_y(pop_vel).scaled_local(Vector3.ONE * base_scale)
	else:
		node.global_basis = init_rot.scaled_local(Vector3.ONE * base_scale)
	node.visible = true


func _spawn_crumb(at: Vector3, normal: Vector3, material_id: int, variant: int, scale_boost := 1.0) -> void:
	var debris := _debris()
	if debris == null:
		return
	while _crumbs.size() >= MAX_CRUMBS:
		var oldest: Dictionary = _crumbs.pop_front()
		var old_body: RigidBody3D = oldest.get("body")
		if is_instance_valid(old_body):
			old_body.queue_free()
	var s := _rng.randf_range(0.68, 1.10) * scale_boost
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
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON # a physics body, unlike the rest here
	body.global_position = at
	body.reset_physics_interpolation()
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var spread := Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(0.2, 0.8), _rng.randf_range(-0.7, 0.7))
	body.linear_velocity = (n + spread).normalized() * _rng.randf_range(3.5, 6.2)
	body.angular_velocity = Vector3(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-10.0, 10.0), _rng.randf_range(-10.0, 10.0))
	_crumbs.append({
		"body": body,
		"mesh": mesh_inst,
		"age": 0.0,
		"life": _rng.randf_range(1.1, 1.7),
		"base_scale": s,
	})


func _emit_dust_puff(at: Vector3, normal: Vector3, tint: Color, scale_mult := 1.0) -> void:
	if _dust_puffs.is_empty():
		return
	var idx := _dust_cursor
	_dust_cursor = (_dust_cursor + 1) % _dust_puffs.size()
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.2, 1.0), _rng.randf_range(-1.0, 1.0))
	if dir.length_squared() < 0.001:
		dir = Vector3.UP
	dir = (dir.normalized() * 0.65 + n * 0.55).normalized()
	var p: Dictionary = _dust_puffs[idx]
	p.active = true
	p.age = 0.0
	p.life = _rng.randf_range(0.48, 0.70)
	p.pos = at + dir * _rng.randf_range(0.05, 0.28 * scale_mult)
	p.vel = dir * _rng.randf_range(1.0, 2.5) + Vector3.UP * 0.4
	p.gravity = 0.45
	p.damping = 3.0
	p.start_scale = _rng.randf_range(0.80, 1.25) * scale_mult
	p.end_scale = float(p.start_scale) * _rng.randf_range(1.65, 2.10)
	p.color = tint
	p.phase = _rng.randf()
	p.tint_mix = _rng.randf_range(0.1, 0.55)


func _emit_splash_puff(at: Vector3, tint: Color, scale_mult := 1.0, submerged := false) -> void:
	if _splash_puffs.is_empty():
		return
	var idx := _splash_cursor
	_splash_cursor = (_splash_cursor + 1) % _splash_puffs.size()
	var angle := _rng.randf() * TAU
	var horiz := Vector3(cos(angle), 0.0, sin(angle))
	var p: Dictionary = _splash_puffs[idx]
	p.active = true
	p.age = 0.0
	p.life = _rng.randf_range(0.40, 0.62)
	if submerged:
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.4, 0.8), _rng.randf_range(-1.0, 1.0)).normalized()
		p.pos = at + dir * _rng.randf_range(0.04, 0.26 * scale_mult)
		p.vel = dir * _rng.randf_range(0.6, 1.6) + Vector3.UP * 0.45
		p.gravity = 0.6
		p.damping = 2.6
	else:
		p.pos = at + horiz * _rng.randf_range(0.04, 0.34 * scale_mult) + Vector3.UP * _rng.randf_range(0.18, 0.42)
		p.vel = horiz * _rng.randf_range(1.2, 2.8) + Vector3.UP * _rng.randf_range(2.0, 3.8)
		p.gravity = -7.5
		p.damping = 2.2
	p.start_scale = _rng.randf_range(0.72, 1.15) * scale_mult
	p.end_scale = float(p.start_scale) * _rng.randf_range(1.55, 2.0)
	p.color = tint
	p.phase = _rng.randf()
	p.tint_mix = _rng.randf_range(0.3, 0.85)



func _dust_tint(color: Color) -> Color:
	return color.lerp(Color(0.84, 0.82, 0.78), 0.32).lightened(0.14)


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
	var size_boost := clampf(1.0 + (radius - 1.0), 1.25, 2.0)
	var chip_count := clampi(roundi(3.0 + radius * 2.4), 4, 14)
	for _i in chip_count:
		var mat_id := _weighted_pick(mats, total)
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, spread * 0.55) + n * _rng.randf_range(0.0, spread * 0.3)
		var scale_factor := _rng.randf_range(0.70, 1.20) * size_boost
		_spawn_homing(pos, n, mat_id, _rng.randi_range(0, 9), scale_factor)
	var crumb_count := clampi(roundi(1.0 + radius * 0.65), 1, 4)
	for _i in crumb_count:
		var mat_id := _weighted_pick(mats, total)
		var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)).normalized()
		var pos := at + dir * _rng.randf_range(0.0, spread * 0.5) + n * _rng.randf_range(0.0, spread * 0.25)
		_spawn_crumb(pos, n, mat_id, _rng.randi_range(0, 9), clampf(size_boost, 1.0, 999.0))
	var dust_tint := _dust_tint(debris.material_color(dominant))
	var dust_scale := 1.0 + clampf((radius - 1.0) * 0.16, 0.0, 0.75)
	for _i in _rng.randi_range(5, 8):
		_emit_dust_puff(at + n * 0.24, n, dust_tint, dust_scale)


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
		_spawn_homing(pos, n, material_id, _rng.randi_range(0, 9), _rng.randf_range(0.70, 1.15))
	var tint := _dust_tint(debris.material_color(material_id))
	for _i in _rng.randi_range(3, 5):
		_emit_dust_puff(at + Vector3.UP * 0.18, Vector3.UP, tint, 0.95)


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
	var tint := Color(0.84, 0.95, 1.0) if not _harmful_water else Color(0.74, 0.72, 0.96)
	for _i in _rng.randi_range(4, 6):
		_emit_splash_puff(at, tint, 0.95, false)


func emit_water_siphon(at: Vector3, radius: float) -> void:
	if _headless:
		return
	var flood_y := at.y
	var submerged := false
	var cam_pos := at + Vector3.UP * 2.0
	var cam_fwd := Vector3.FORWARD
	if _player != null and _player.city != null and _player.city.flood != null:
		flood_y = _player.city.flood.level
	if _player != null and _player.camera != null:
		cam_pos = _player.camera.global_position
		cam_fwd = -_player.camera.global_basis.z
		submerged = cam_pos.y <= flood_y + 0.02

	var origin := at
	var dist := origin.distance_to(cam_pos)
	if dist < 0.75:
		# Avoid spawning droplets behind the eye when looking straight down while swimming.
		var fwd_flat := Vector3(cam_fwd.x, 0.0, cam_fwd.z)
		if fwd_flat.length_squared() > 0.01:
			origin += fwd_flat.normalized() * (0.75 - dist)
		dist = origin.distance_to(cam_pos)

	var count := clampi(roundi(6.0 + radius * 1.6), 7, 12)
	var spread := minf(radius * 0.50, 1.35)
	spread = minf(spread, maxf(dist * 0.42, 0.24))
	var size_boost := clampf(1.0 + (radius - 1.0) * 0.12, 0.95, 1.45)
	var surface_y := maxf(origin.y, flood_y)
	var min_y := -1e9 if submerged else surface_y + 0.05

	for _i in count:
		var pos: Vector3
		if submerged:
			var dir := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.6, 0.8), _rng.randf_range(-1.0, 1.0)).normalized()
			pos = origin + dir * _rng.randf_range(0.0, spread)
		else:
			var angle := _rng.randf() * TAU
			var r := sqrt(_rng.randf()) * spread
			pos = Vector3(origin.x + cos(angle) * r, surface_y + _rng.randf_range(0.08, 0.24), origin.z + sin(angle) * r)
		var glob_scale := _rng.randf_range(0.85, 1.40) * size_boost
		_spawn_homing(pos, Vector3.UP, Mat.WATER, _rng.randi_range(0, WATER_GLOB_VARIANTS - 1), glob_scale, true, min_y)

	var splash_tint := Color(0.86, 0.96, 1.0) if not _harmful_water else Color(0.76, 0.72, 0.98)
	var splash_scale := clampf(0.95 + (radius - 1.0) * 0.14, 0.90, 1.50)
	var puff_base := origin if submerged else Vector3(origin.x, surface_y, origin.z)
	for _i in _rng.randi_range(5, 7):
		_emit_splash_puff(puff_base, splash_tint, splash_scale, submerged)
