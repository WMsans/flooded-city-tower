class_name LightningBolt
extends Node3D
## Procedural lightning strike + telegraph arcs; spawns, fades, and frees itself.

const BOLT_SHADER := preload("res://game/look/weather/shaders/lightning_bolt.gdshader")

const BOLT_HEIGHT := 140.0
const BOLT_LIFETIME := 0.24
const BOLT_PRIORITY := 4
const TELEGRAPH_HEIGHT := 6.0
const TELEGRAPH_PRIORITY := 3
const SPARK_AMOUNT := 36
const SPARK_LIFETIME := 0.42

enum Mode { BOLT, TELEGRAPH }

var _mode: int = Mode.BOLT
var _age := 0.0
var _duration := BOLT_LIFETIME
var _phase := 0.0
var _arc_mats: Array[ShaderMaterial] = []
var _spark_mat: ShaderMaterial
var _spark_node: GPUParticles3D


## Jagged branching cel lightning bolt from `at + UP * 140` down to `at`.
static func spawn_bolt(parent: Node3D, at: Vector3) -> void:
	if not _can_spawn(parent):
		return
	var bolt := LightningBolt.new()
	bolt.name = &"LightningBolt"
	bolt._mode = Mode.BOLT
	bolt._duration = BOLT_LIFETIME
	parent.add_child(bolt)
	bolt.top_level = true
	bolt.global_position = at
	bolt._build_bolt(parent, at)


## Rising electric-blue static arcs + crackle sparks marking the strike target.
static func spawn_telegraph(parent: Node3D, at: Vector3, duration: float) -> void:
	if not _can_spawn(parent):
		return
	var telegraph := LightningBolt.new()
	telegraph.name = &"LightningTelegraph"
	telegraph._mode = Mode.TELEGRAPH
	telegraph._duration = maxf(duration, 0.05)
	parent.add_child(telegraph)
	telegraph.top_level = true
	telegraph.global_position = at
	telegraph._build_telegraph(parent, at)


static func _can_spawn(parent: Node3D) -> bool:
	if parent == null or not is_instance_valid(parent):
		return false
	if DisplayServer.get_name() == "headless":
		return false
	if not parent.is_inside_tree():
		return false
	return true


static func _flood_y(parent: Node3D) -> float:
	if parent != null and is_instance_valid(parent):
		var rig_node: Variant = parent.get(&"rig")
		if rig_node is Object and is_instance_valid(rig_node):
			var city_node: Variant = (rig_node as Object).get(&"city")
			if city_node is CityWorld and is_instance_valid(city_node):
				return (city_node as CityWorld).flood.level
	return -1000000.0


func _build_bolt(parent: Node3D, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_phase = rng.randf() * TAU
	var flood := _flood_y(parent)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()

	var segs := rng.randi_range(10, 14)
	var trunk: Array[Vector3] = []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var y := BOLT_HEIGHT * t
		var x := 0.0
		var z := 0.0
		if i > 0 and i < segs:
			var amp := lerpf(11.0, 4.5, t)
			var sign_x := 1.0 if i % 2 == 0 else -1.0
			x = sign_x * rng.randf_range(amp * 0.35, amp)
			z = rng.randf_range(-amp, amp) * 0.55
		trunk.append(Vector3(x, y, z))
	_append_ribbon(verts, normals, uvs, uv2s, indices, trunk, 1.5, 1.1)

	for _b in rng.randi_range(2, 4):
		var start_idx := rng.randi_range(maxi(2, int(float(segs) * 0.2)), maxi(2, segs - 2))
		var start := trunk[mini(start_idx, trunk.size() - 2)]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var branch_len := rng.randf_range(22.0, 48.0)
		var dir := Vector3(side, rng.randf_range(-0.25, 0.45), rng.randf_range(-0.6, 0.6)).normalized()
		var bsegs := rng.randi_range(3, 5)
		var branch: Array[Vector3] = [start]
		for j in range(1, bsegs + 1):
			var t := float(j) / float(bsegs)
			var p := start + dir * branch_len * t \
				+ Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			p.y = maxf(p.y, 0.5)
			branch.append(p)
		_append_ribbon(verts, normals, uvs, uv2s, indices, branch, 0.75, 0.25)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	mat.shader = BOLT_SHADER
	mat.render_priority = BOLT_PRIORITY
	mat.set_shader_parameter(&"fade", 1.0)
	mat.set_shader_parameter(&"flood_y", flood)
	_arc_mats.append(mat)

	var node := MeshInstance3D.new()
	node.name = &"BoltMesh"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _build_telegraph(parent: Node3D, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_phase = rng.randf() * TAU
	var flood := _flood_y(parent)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var arc_count := rng.randi_range(3, 4)
	for _a in arc_count:
		var base_ang := rng.randf() * TAU
		var base_off := Vector3(cos(base_ang), 0.0, sin(base_ang)) * rng.randf_range(0.05, 0.32)
		var segs := 7
		var pts: Array[Vector3] = []
		for j in segs + 1:
			var t := float(j) / float(segs)
			var y := TELEGRAPH_HEIGHT * t
			var jitter := 0.42 * (0.4 + 0.6 * sin(t * PI))
			var x := 0.0 if j == 0 or j == segs else rng.randf_range(-jitter, jitter)
			var z := 0.0 if j == 0 or j == segs else rng.randf_range(-jitter, jitter)
			pts.append(base_off * (1.0 - t) + Vector3(x, y, z))
		_append_ribbon(verts, normals, uvs, uv2s, indices, pts, 0.05, 0.02)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat := ShaderMaterial.new()
	mat.shader = BOLT_SHADER
	mat.render_priority = TELEGRAPH_PRIORITY
	mat.set_shader_parameter(&"fade", 0.35)
	mat.set_shader_parameter(&"max_half_angle", 0.0035)
	mat.set_shader_parameter(&"flood_y", flood)
	mat.set_shader_parameter(&"core_color", Vector3(1.5, 2.1, 3.2))
	mat.set_shader_parameter(&"edge_color", Color(0.22, 0.48, 1.0))
	_arc_mats.append(mat)

	var arcs := MeshInstance3D.new()
	arcs.name = &"ArcStrips"
	arcs.mesh = mesh
	arcs.material_override = mat
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arcs)

	_spark_mat = ShaderMaterial.new()
	_spark_mat.shader = BOLT_SHADER
	_spark_mat.render_priority = TELEGRAPH_PRIORITY
	_spark_mat.set_shader_parameter(&"fade", 0.45)
	_spark_mat.set_shader_parameter(&"billboard", 1.0)
	_spark_mat.set_shader_parameter(&"flood_y", flood)
	_spark_mat.set_shader_parameter(&"core_color", Vector3(1.6, 2.2, 3.2))
	_spark_mat.set_shader_parameter(&"edge_color", Color(0.22, 0.48, 1.0))

	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.55)
	quad.material = _spark_mat

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.45
	proc.gravity = Vector3(0.0, -6.0, 0.0)
	proc.direction = Vector3.UP
	proc.spread = 75.0
	proc.initial_velocity_min = 1.6
	proc.initial_velocity_max = 4.6

	_spark_node = GPUParticles3D.new()
	_spark_node.name = &"Sparks"
	_spark_node.amount = SPARK_AMOUNT
	_spark_node.lifetime = SPARK_LIFETIME
	_spark_node.local_coords = false
	_spark_node.process_material = proc
	_spark_node.draw_pass_1 = quad
	_spark_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark_node.amount_ratio = 0.25
	add_child(_spark_node)


func _process(dt: float) -> void:
	_age += dt
	match _mode:
		Mode.BOLT:
			var k := clampf(1.0 - _age / maxf(_duration, 0.001), 0.0, 1.0)
			var flicker := 0.72 + 0.28 * sin(_age * 120.0 + _phase)
			var fade := k * k * flicker
			for mat in _arc_mats:
				if mat != null:
					mat.set_shader_parameter(&"fade", fade)
			if _age >= _duration:
				queue_free()
		Mode.TELEGRAPH:
			var progress := clampf(_age / maxf(_duration, 0.001), 0.0, 1.0)
			var flicker := 0.55 + 0.45 * sin(_age * 38.0 + _phase)
			var fade := lerpf(0.55, 1.05, progress) * flicker
			for mat in _arc_mats:
				if mat != null:
					mat.set_shader_parameter(&"fade", fade)
			if _spark_node != null:
				_spark_node.amount_ratio = clampf(lerpf(0.25, 1.0, progress), 0.05, 1.0)
			if _spark_mat != null:
				_spark_mat.set_shader_parameter(&"fade", lerpf(0.45, 1.0, progress) * (0.75 + 0.25 * flicker))
			if _age >= _duration:
				if _spark_node != null:
					_spark_node.emitting = false
				queue_free()


static func _append_ribbon(verts: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, indices: PackedInt32Array,
		pts: Array[Vector3], half_w0: float, half_w1: float) -> void:
	var n := pts.size() - 1
	if n <= 0:
		return
	for s in n:
		var p0 := pts[s]
		var p1 := pts[s + 1]
		var d := p1 - p0
		if d.length_squared() < 1e-8:
			continue
		d = d.normalized()
		var t0 := float(s) / float(n)
		var t1 := float(s + 1) / float(n)
		var w0 := lerpf(half_w0, half_w1, t0)
		var w1 := lerpf(half_w0, half_w1, t1)
		var base := verts.size()
		# Centerline + tangent; the shader billboards the strip toward the live camera.
		verts.append(p0)
		verts.append(p0)
		verts.append(p1)
		verts.append(p1)
		normals.append(d)
		normals.append(d)
		normals.append(d)
		normals.append(d)
		uvs.append(Vector2(0.0, t0))
		uvs.append(Vector2(1.0, t0))
		uvs.append(Vector2(0.0, t1))
		uvs.append(Vector2(1.0, t1))
		uv2s.append(Vector2(w0, 0.0))
		uv2s.append(Vector2(w0, 0.0))
		uv2s.append(Vector2(w1, 0.0))
		uv2s.append(Vector2(w1, 0.0))
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base + 1)
		indices.append(base + 3)
		indices.append(base + 2)
