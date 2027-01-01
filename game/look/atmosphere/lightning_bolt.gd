class_name LightningBolt
extends Node3D
## Procedural textured lightning strike, telegraph arcs, and spire crown arcs.
## Spawns, animates, fades, and frees itself cleanly.

const BOLT_SHADER := preload("res://game/look/atmosphere/shaders/lightning_bolt.gdshader")
const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const TRAIL_TEX := preload("res://game/look/atmosphere/textures/lightning_trail.png")
const BILLOW_TEX := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const WISP_TEX := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const CURL_TEX := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

const BOLT_HEIGHT := 140.0
const BOLT_LIFETIME := 0.28
const MIST_LIFETIME := 0.62
const BOLT_PRIORITY := 4
const TELEGRAPH_HEIGHT := 6.0
const TELEGRAPH_PRIORITY := 3
const CROWN_ARC_LIFETIME := 0.22
const SPARK_AMOUNT := 36
const SPARK_LIFETIME := 0.42

const CORE_COLOR := Vector3(2.8, 2.744, 2.352) ## Color(1.0, 0.98, 0.84) * 2.8 HDR
const CORONA_COLOR := Color(0.46, 0.54, 0.96)
const TELEGRAPH_CORE := Vector3(2.3, 2.35, 2.6)
const TELEGRAPH_CORONA := Color(0.38, 0.50, 0.98)

enum Mode { BOLT, TELEGRAPH, CROWN_ARC }

var _mode: int = Mode.BOLT
var _age := 0.0
var _duration := BOLT_LIFETIME
var _total_life := BOLT_LIFETIME
var _phase := 0.0
var _arc_mats: Array[ShaderMaterial] = []
var _bolt_node: MeshInstance3D
var _mist_node: MeshInstance3D
var _mist_mat: ShaderMaterial
var _spark_mat: ShaderMaterial
var _spark_node: GPUParticles3D


## Jagged branching lightning bolt from `at + UP * 140` down to `at`, with soft impact mist glow.
static func spawn_bolt(parent: Node3D, at: Vector3, flood_y := 0.0) -> void:
	if not _can_spawn(parent):
		return
	var bolt := LightningBolt.new()
	bolt.name = &"LightningBolt"
	bolt._mode = Mode.BOLT
	bolt._duration = BOLT_LIFETIME
	bolt._total_life = maxf(BOLT_LIFETIME, MIST_LIFETIME)
	parent.add_child(bolt)
	bolt.top_level = true
	bolt.global_position = at
	bolt.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # animated in _process
	bolt._build_bolt(at, flood_y)


## Rising static arcs + crackle sparks marking an incoming strike target.
static func spawn_telegraph(parent: Node3D, at: Vector3, duration: float, flood_y := 0.0) -> void:
	if not _can_spawn(parent):
		return
	var telegraph := LightningBolt.new()
	telegraph.name = &"LightningTelegraph"
	telegraph._mode = Mode.TELEGRAPH
	telegraph._duration = maxf(duration, 0.05)
	telegraph._total_life = telegraph._duration
	parent.add_child(telegraph)
	telegraph.top_level = true
	telegraph.global_position = at
	telegraph.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # animated in _process
	telegraph._build_telegraph(flood_y)


## Short crackling static arcs dancing across a sphere crown (e.g. Beacon Spire finial).
static func spawn_crown_arc(parent: Node3D, center: Vector3, radius: float, flood_y := 0.0) -> void:
	if not _can_spawn(parent):
		return
	var arc := LightningBolt.new()
	arc.name = &"LightningCrownArc"
	arc._mode = Mode.CROWN_ARC
	arc._duration = CROWN_ARC_LIFETIME
	arc._total_life = CROWN_ARC_LIFETIME
	parent.add_child(arc)
	arc.top_level = true
	arc.global_position = center
	arc.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # animated in _process
	arc._build_crown_arc(maxf(radius, 0.5), flood_y)


static func _can_spawn(parent: Node3D) -> bool:
	if parent == null or not is_instance_valid(parent):
		return false
	if DisplayServer.get_name() == "headless":
		return false
	if not parent.is_inside_tree():
		return false
	return true


func _build_bolt(at: Vector3, flood: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_phase = rng.randf() * TAU

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()

	var segs := rng.randi_range(11, 15)
	var trunk: Array[Vector3] = []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var y := BOLT_HEIGHT * t
		var x := 0.0
		var z := 0.0
		if i > 0 and i < segs:
			var amp := lerpf(10.5, 4.2, t)
			var sign_x := 1.0 if i % 2 == 0 else -1.0
			x = sign_x * rng.randf_range(amp * 0.35, amp)
			z = rng.randf_range(-amp, amp) * 0.55
		trunk.append(Vector3(x, y, z))
	_append_ribbon(verts, normals, uvs, uv2s, indices, trunk, 2.0, 1.4)

	for _b in rng.randi_range(3, 5):
		var start_idx := rng.randi_range(maxi(2, int(float(segs) * 0.18)), maxi(2, segs - 2))
		var start := trunk[mini(start_idx, trunk.size() - 2)]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var branch_len := rng.randf_range(20.0, 48.0)
		var dir := Vector3(side, rng.randf_range(-0.28, 0.45), rng.randf_range(-0.6, 0.6)).normalized()
		var bsegs := rng.randi_range(3, 5)
		var branch: Array[Vector3] = [start]
		for j in range(1, bsegs + 1):
			var t := float(j) / float(bsegs)
			var p := start + dir * branch_len * t \
				+ Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			p.y = maxf(p.y, 0.5)
			branch.append(p)
		_append_ribbon(verts, normals, uvs, uv2s, indices, branch, 0.95, 0.32)

	var mat := _make_bolt_mat(BOLT_PRIORITY, 1.0, 0.015, flood, CORE_COLOR, CORONA_COLOR)
	mat.set_shader_parameter(&"trail_v_scale", 1.35)
	mat.set_shader_parameter(&"trail_v_offset", rng.randf())
	_arc_mats.append(mat)

	_bolt_node = MeshInstance3D.new()
	_bolt_node.name = &"BoltMesh"
	_bolt_node.mesh = _build_array_mesh(verts, normals, uvs, uv2s, indices)
	_bolt_node.material_override = mat
	_bolt_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bolt_node)

	# Brief soft illuminated impact mist bloom hugging the strike point.
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = MIST_SHADER
	_mist_mat.render_priority = BOLT_PRIORITY - 1
	_mist_mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	_mist_mat.set_shader_parameter(&"envelope_power", 1.50)
	_mist_mat.set_shader_parameter(&"noise_tex", BILLOW_TEX)
	_mist_mat.set_shader_parameter(&"detail_tex", WISP_TEX)
	_mist_mat.set_shader_parameter(&"curl_tex", CURL_TEX)
	_mist_mat.set_shader_parameter(&"warp_strength", 0.09)
	_mist_mat.set_shader_parameter(&"base_color", Color(0.54, 0.62, 0.96))
	_mist_mat.set_shader_parameter(&"lit_color", Color(1.0, 0.97, 0.86))
	_mist_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.98, 0.88))
	_mist_mat.set_shader_parameter(&"rim_strength", 0.55)
	_mist_mat.set_shader_parameter(&"emissive_gain", 1.65)
	_mist_mat.set_shader_parameter(&"opacity", 0.88)
	_mist_mat.set_shader_parameter(&"use_instance_custom", 0.0)
	_mist_mat.set_shader_parameter(&"use_shelter", 0.0)
	_mist_mat.set_shader_parameter(&"soft_fade_dist", 2.2)
	_mist_mat.set_shader_parameter(&"near_fade_start", 0.5)
	_mist_mat.set_shader_parameter(&"near_fade_end", 1.6)
	_mist_mat.set_shader_parameter(&"flood_y", flood - 0.1)
	_mist_mat.set_shader_parameter(&"water_fade_dist", 0.6)
	_mist_mat.set_shader_parameter(&"erode_amount", 0.03)
	_mist_mat.set_shader_parameter(&"erode_strength", 0.38)
	_mist_mat.set_shader_parameter(&"erode_softness", 0.38)

	var puff_quad := QuadMesh.new()
	puff_quad.size = Vector2(1.0, 1.0)
	_mist_node = MeshInstance3D.new()
	_mist_node.name = &"ImpactMist"
	_mist_node.mesh = puff_quad
	_mist_node.material_override = _mist_mat
	_mist_node.position = Vector3(0.0, maxf(1.4, flood - at.y + 1.4), 0.0)
	_mist_node.scale = Vector3(3.2, 2.6, 1.0)
	_mist_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mist_node)


func _build_telegraph(flood: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_phase = rng.randf() * TAU

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var arc_count := rng.randi_range(3, 5)
	for _a in arc_count:
		var base_ang := rng.randf() * TAU
		var base_off := Vector3(cos(base_ang), 0.0, sin(base_ang)) * rng.randf_range(0.06, 0.36)
		var segs := 7
		var pts: Array[Vector3] = []
		for j in segs + 1:
			var t := float(j) / float(segs)
			var y := TELEGRAPH_HEIGHT * t
			var jitter := 0.44 * (0.4 + 0.6 * sin(t * PI))
			var x := 0.0 if j == 0 or j == segs else rng.randf_range(-jitter, jitter)
			var z := 0.0 if j == 0 or j == segs else rng.randf_range(-jitter, jitter)
			pts.append(base_off * (1.0 - t) + Vector3(x, y, z))
		_append_ribbon(verts, normals, uvs, uv2s, indices, pts, 0.065, 0.025)

	var mat := _make_bolt_mat(TELEGRAPH_PRIORITY, 0.35, 0.004, flood, TELEGRAPH_CORE, TELEGRAPH_CORONA)
	mat.set_shader_parameter(&"trail_v_scale", 1.1)
	mat.set_shader_parameter(&"trail_v_offset", rng.randf())
	_arc_mats.append(mat)

	var arcs := MeshInstance3D.new()
	arcs.name = &"ArcStrips"
	arcs.mesh = _build_array_mesh(verts, normals, uvs, uv2s, indices)
	arcs.material_override = mat
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arcs)

	_spark_mat = _make_bolt_mat(TELEGRAPH_PRIORITY, 0.45, 0.012, flood, TELEGRAPH_CORE, TELEGRAPH_CORONA)
	_spark_mat.set_shader_parameter(&"billboard", 1.0)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.52)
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


func _build_crown_arc(radius: float, flood: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_phase = rng.randf() * TAU

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()

	var arc_count := rng.randi_range(2, 4)
	for _a in arc_count:
		var a0 := _rand_unit_dir(rng) * radius * rng.randf_range(0.55, 1.0)
		var a1 := _rand_unit_dir(rng) * radius * rng.randf_range(0.75, 1.15)
		var segs := rng.randi_range(5, 7)
		var pts: Array[Vector3] = []
		var jitter := clampf(radius * 0.24, 0.25, 2.2)
		for j in segs + 1:
			var t := float(j) / float(segs)
			var p := a0.lerp(a1, t)
			if j > 0 and j < segs:
				var env := sin(t * PI)
				p += Vector3(
					rng.randf_range(-jitter, jitter),
					rng.randf_range(-jitter, jitter),
					rng.randf_range(-jitter, jitter)
				) * env
			pts.append(p)
		var w0 := clampf(radius * 0.055, 0.08, 0.42)
		_append_ribbon(verts, normals, uvs, uv2s, indices, pts, w0, w0 * 0.45)

	var mat := _make_bolt_mat(BOLT_PRIORITY, 0.9, 0.012, flood, CORE_COLOR * 0.92, CORONA_COLOR)
	mat.set_shader_parameter(&"trail_v_scale", 1.0)
	mat.set_shader_parameter(&"trail_v_offset", rng.randf())
	_arc_mats.append(mat)

	var arcs := MeshInstance3D.new()
	arcs.name = &"CrownArcs"
	arcs.mesh = _build_array_mesh(verts, normals, uvs, uv2s, indices)
	arcs.material_override = mat
	arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arcs)


func _process(dt: float) -> void:
	_age += dt
	match _mode:
		Mode.BOLT:
			var k := clampf(1.0 - _age / maxf(_duration, 0.001), 0.0, 1.0)
			var flicker := 0.72 + 0.28 * sin(_age * 115.0 + _phase)
			var fade := k * k * flicker
			for mat in _arc_mats:
				if mat != null:
					mat.set_shader_parameter(&"fade", fade)
			if _bolt_node != null and _age >= _duration:
				_bolt_node.visible = false
			if _mist_node != null and _mist_mat != null:
				var mt := clampf(_age / maxf(MIST_LIFETIME, 0.001), 0.0, 1.0)
				var ease_out := 1.0 - pow(1.0 - mt, 2.0)
				_mist_node.scale = Vector3(lerpf(3.2, 8.8, ease_out), lerpf(2.6, 6.2, ease_out), 1.0)
				_mist_mat.set_shader_parameter(&"opacity", 0.88 * pow(1.0 - mt, 1.6))
				_mist_mat.set_shader_parameter(&"erode_amount", lerpf(0.05, 0.62, mt))
				_mist_mat.set_shader_parameter(&"emissive_gain", lerpf(1.65, 0.85, mt))
			if _age >= _total_life:
				queue_free()
		Mode.TELEGRAPH:
			var progress := clampf(_age / maxf(_duration, 0.001), 0.0, 1.0)
			var flicker := 0.58 + 0.42 * sin(_age * 38.0 + _phase)
			var fade := lerpf(0.55, 1.05, progress) * flicker
			for mat in _arc_mats:
				if mat != null:
					mat.set_shader_parameter(&"fade", fade)
					mat.set_shader_parameter(&"trail_v_offset", fmod(_age * 2.4 + _phase, 1.0))
			if _spark_node != null:
				_spark_node.amount_ratio = clampf(lerpf(0.25, 1.0, progress), 0.05, 1.0)
			if _spark_mat != null:
				_spark_mat.set_shader_parameter(&"fade", lerpf(0.45, 1.0, progress) * (0.75 + 0.25 * flicker))
			if _age >= _duration:
				if _spark_node != null:
					_spark_node.emitting = false
				queue_free()
		Mode.CROWN_ARC:
			var k := clampf(1.0 - _age / maxf(_duration, 0.001), 0.0, 1.0)
			var flicker := 0.62 + 0.38 * sin(_age * 96.0 + _phase)
			var fade := k * flicker
			for mat in _arc_mats:
				if mat != null:
					mat.set_shader_parameter(&"fade", fade)
			if _age >= _duration:
				queue_free()


static func _make_bolt_mat(priority: int, fade_val: float, max_ang: float,
		flood: float, core: Vector3, edge: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BOLT_SHADER
	mat.render_priority = priority
	mat.set_shader_parameter(&"trail_tex", TRAIL_TEX)
	mat.set_shader_parameter(&"fade", fade_val)
	mat.set_shader_parameter(&"max_half_angle", max_ang)
	mat.set_shader_parameter(&"flood_y", flood)
	mat.set_shader_parameter(&"core_color", core)
	mat.set_shader_parameter(&"edge_color", edge)
	return mat


static func _build_array_mesh(verts: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _rand_unit_dir(rng: RandomNumberGenerator) -> Vector3:
	var z := rng.randf_range(-0.6, 1.0)
	var r := sqrt(maxf(1.0 - z * z, 0.0))
	var theta := rng.randf() * TAU
	return Vector3(cos(theta) * r, z, sin(theta) * r).normalized()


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
