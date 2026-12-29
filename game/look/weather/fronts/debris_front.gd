class_name DebrisFront
extends WeatherFrontPiece
## Storm Debris front: bruised faceted storm shelves, dark debris curtain, and shared falling-debris visuals.

const DEBRIS_SHADER := preload("res://game/look/weather/shaders/debris_cloud.gdshader")
const RAIN_CURTAIN_SHADER := preload("res://game/look/weather/shaders/rain_curtain.gdshader")
const TELEGRAPH_SHADER := preload("res://game/look/weather/shaders/debris_telegraph.gdshader")

const CURTAIN_HEIGHT := 480.0
const CURTAIN_ARC := deg_to_rad(54.0)
const CURTAIN_COLS := 32
const SHELF_COUNT := 5
const TELEGRAPH_SIZE := 1.5
const BURST_LIFE := 0.7

const LIT_COLOR := Color(0.52, 0.44, 0.35)
const MID_COLOR := Color(0.29, 0.26, 0.26)
const SHADOW_COLOR := Color(0.11, 0.10, 0.11)
const RIM_COLOR := Color(0.72, 0.56, 0.36)
const CURTAIN_COLOR := Color(0.26, 0.21, 0.16)

var _built := false
var _shelves: Array[Dictionary] = []
var _curtain: MeshInstance3D
var _curtain_mat: ShaderMaterial
var _storm: StormDebris
var _chunk_mats: Array[ShaderMaterial] = []


func setup(ctx: WeatherContext) -> void:
	_build()
	update_state(ctx)


func _build() -> void:
	if _built:
		return
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["debris_front", SHELF_COUNT])

	for i in SHELF_COUNT:
		var width := rng.randf_range(740.0, 960.0)
		var height := rng.randf_range(280.0, 400.0)
		var mesh := CloudMeshes.make_storm_shelf(600 + i, width, height, 0.55)
		var mat := ShaderMaterial.new()
		mat.shader = DEBRIS_SHADER
		mat.render_priority = -10
		var node := MeshInstance3D.new()
		node.name = "DebrisShelf%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_shelves.append({
			node = node,
			mat = mat,
			lateral = lerpf(-0.32, 0.32, float(i) / float(SHELF_COUNT - 1)) + rng.randf_range(-0.03, 0.03),
			radius = rng.randf_range(2420.0, 2600.0),
			height = rng.randf_range(180.0, 320.0),
			scale_wide = rng.randf_range(1.0, 1.35),
			scale_flat = rng.randf_range(0.85, 1.15),
			scale_depth = rng.randf_range(0.80, 1.05),
			yaw = rng.randf_range(-0.18, 0.18),
			phase = rng.randf() * TAU,
		})

	_curtain_mat = ShaderMaterial.new()
	_curtain_mat.shader = RAIN_CURTAIN_SHADER
	_curtain_mat.render_priority = -8
	_curtain = MeshInstance3D.new()
	_curtain.name = &"DebrisCurtain"
	_curtain.mesh = CloudMeshes.make_horizon_arc_curtain(2470.0, CURTAIN_ARC, CURTAIN_HEIGHT, CURTAIN_COLS)
	_curtain.material_override = _curtain_mat
	_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curtain)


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

	var upwind := slot_direction(ctx.upwind_dir)
	upwind.y = 0.0
	upwind = upwind.normalized() if upwind.length_squared() > 1e-6 else Vector3.BACK
	var slot_angle := atan2(upwind.x, upwind.z)
	var overcast := clampf(0.48 + 0.34 * approach + 0.16 * squall, 0.0, 1.0)

	for s in _shelves:
		var node: MeshInstance3D = s.node
		var angle := slot_angle + float(s.lateral)
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var bob := sin(ctx.time * 0.24 + float(s.phase)) * 7.0
		node.position = dir * float(s.radius) + Vector3.UP * (float(s.height) + bob)
		node.rotation.y = slot_angle + float(s.yaw)
		node.scale = Vector3(float(s.scale_wide), float(s.scale_flat), float(s.scale_depth))
		var opacity := sky_vis * lerpf(0.78, 0.98, approach)
		node.visible = opacity >= 0.02
		if not node.visible:
			continue
		var mat: ShaderMaterial = s.mat
		apply_sky_common(mat, ctx)
		mat.set_shader_parameter(&"lit_color", LIT_COLOR)
		mat.set_shader_parameter(&"mid_color", MID_COLOR)
		mat.set_shader_parameter(&"shadow_color", SHADOW_COLOR)
		mat.set_shader_parameter(&"rim_color", RIM_COLOR)
		mat.set_shader_parameter(&"overcast", overcast)
		mat.set_shader_parameter(&"opacity", opacity)
		mat.set_shader_parameter(&"flood_y", ctx.flood_level)

	var storm := _resolve_storm()
	if storm != null:
		for chunk_mat in _chunk_mats:
			apply_sky_common(chunk_mat, ctx)
			chunk_mat.set_shader_parameter(&"overcast", overcast)
			chunk_mat.set_shader_parameter(&"flood_y", ctx.flood_level)

	var curtain_opacity := sky_vis * (1.0 - advance) * lerpf(0.78, 1.0, squall)
	_curtain.visible = curtain_opacity >= 0.02
	if _curtain.visible:
		_curtain.rotation.y = slot_angle
		apply_sky_common(_curtain_mat, ctx)
		_curtain_mat.set_shader_parameter(&"rain_color", CURTAIN_COLOR)
		_curtain_mat.set_shader_parameter(&"opacity", curtain_opacity)
		_curtain_mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		_curtain_mat.set_shader_parameter(&"slant", 0.42)
		_curtain_mat.set_shader_parameter(&"column_count", 16.0)


func _resolve_storm() -> StormDebris:
	if is_instance_valid(_storm) and not _storm.is_queued_for_deletion():
		return _storm
	_storm = null
	_chunk_mats.clear()
	if rig == null or not is_instance_valid(rig):
		return null
	var weather_node: Variant = rig.get(&"weather")
	if not (weather_node is Object and is_instance_valid(weather_node)):
		return null
	var storm_node := (weather_node as Node).get_node_or_null(^"StormDebris")
	_storm = storm_node as StormDebris
	if _storm == null:
		return null
	_storm.child_entered_tree.connect(_on_storm_child_entered)
	_storm.child_exiting_tree.connect(_on_storm_child_exited)
	for child in _storm.get_children():
		_track_chunk(child)
	return _storm


func _on_storm_child_entered(node: Node) -> void:
	_track_chunk(node)


func _on_storm_child_exited(node: Node) -> void:
	if node is MeshInstance3D and node.name == &"DebrisPiece":
		_chunk_mats.erase((node as MeshInstance3D).material_override as ShaderMaterial)


func _track_chunk(node: Node) -> void:
	if node is MeshInstance3D and node.name == &"DebrisPiece":
		var mat := (node as MeshInstance3D).material_override as ShaderMaterial
		if mat != null and not _chunk_mats.has(mat):
			_chunk_mats.append(mat)


func lighting_offset(ctx: WeatherContext) -> WeatherLightingOffset:
	var off := WeatherLightingOffset.new()
	var ramp := clampf(ctx.ramp, 0.0, 1.0)
	var k := ramp * (0.35 + 0.65 * clampf(ctx.approach, 0.0, 1.0))
	off.overcast = 0.60 * ramp
	off.dir_energy_scale = lerpf(1.0, 0.70, ramp)
	off.ambient_tint = Color(0.54, 0.46, 0.38)
	off.ambient_tint_weight = 0.40 * k
	off.ambient_energy_scale = lerpf(1.0, 0.86, ramp)
	off.cel_shadow_tint = Color(0.34, 0.30, 0.30)
	off.cel_highlight_tint = Color(0.66, 0.54, 0.40)
	off.cel_tint_weight = 0.38 * k
	off.fog_tint = Color(0.44, 0.38, 0.32)
	off.fog_tint_weight = 0.35 * k
	off.horizon_tint = Color(0.40, 0.34, 0.28)
	off.horizon_tint_weight = 0.42 * k
	return off


## Irregular faceted rubble/concrete/steel shard with a subtle motion-streak tail.
static func make_debris_chunk(rng: RandomNumberGenerator) -> MeshInstance3D:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = Time.get_ticks_usec()
	var chunk := MeshInstance3D.new()
	chunk.name = &"DebrisPiece"
	chunk.mesh = _make_shard_mesh(rng)
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := ShaderMaterial.new()
	mat.shader = DEBRIS_SHADER
	var lit := Color(0.54, 0.48, 0.40)
	var mid := Color(0.32, 0.29, 0.27)
	var shadow := Color(0.13, 0.12, 0.12)
	match rng.randi_range(0, 2):
		1:
			lit = Color(0.42, 0.44, 0.48)
			mid = Color(0.24, 0.26, 0.30)
			shadow = Color(0.10, 0.11, 0.14)
		2:
			lit = Color(0.52, 0.38, 0.26)
			mid = Color(0.30, 0.22, 0.17)
			shadow = Color(0.13, 0.10, 0.09)
	mat.set_shader_parameter(&"lit_color", lit)
	mat.set_shader_parameter(&"mid_color", mid)
	mat.set_shader_parameter(&"shadow_color", shadow)
	mat.set_shader_parameter(&"rim_color", Color(0.72, 0.58, 0.40))
	mat.set_shader_parameter(&"overcast", 0.25)
	mat.set_shader_parameter(&"opacity", 1.0)
	chunk.material_override = mat

	var tail := MeshInstance3D.new()
	tail.name = &"MotionTail"
	var tail_quad := QuadMesh.new()
	tail_quad.size = Vector2(0.26, 1.25)
	var tail_mat := StandardMaterial3D.new()
	tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tail_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	tail_mat.albedo_color = Color(0.24, 0.20, 0.16, 0.45)
	tail_mat.render_priority = 2
	tail_quad.material = tail_mat
	tail.mesh = tail_quad
	tail.position = Vector3(0.0, 0.78, 0.0)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(tail)
	return chunk


## Flat ground-hugging 1.5 x 1.5 m landing telegraph quad, ready to orient to a surface normal.
static func make_telegraph_ring(flood_y := 0.0) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = &"DebrisTelegraph"
	var quad := PlaneMesh.new()
	quad.size = Vector2(TELEGRAPH_SIZE, TELEGRAPH_SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = TELEGRAPH_SHADER
	mat.render_priority = 2
	mat.set_shader_parameter(&"progress", 0.0)
	mat.set_shader_parameter(&"flood_y", flood_y)
	ring.mesh = quad
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


static func update_telegraph_ring(ring: MeshInstance3D, progress: float, flood_y := 0.0) -> void:
	if ring == null or not is_instance_valid(ring):
		return
	var mat := ring.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"progress", clampf(progress, 0.0, 1.0))
		mat.set_shader_parameter(&"flood_y", flood_y)


## Orthonormal basis with local +Y aligned to the surface normal.
static func orient_to_normal(node: Node3D, normal: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var basis := Basis(Quaternion(Vector3.UP, n))
	if node.is_inside_tree():
		node.global_basis = basis
	else:
		node.transform.basis = basis


## One-shot cel dust/shard burst; auto-frees after BURST_LIFE. Headless-safe no-op.
static func spawn_impact_burst(parent: Node3D, at: Vector3, normal: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if DisplayServer.get_name() == "headless":
		return
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var burst := GPUParticles3D.new()
	burst.name = &"DebrisImpactBurst"
	burst.amount = 14
	burst.lifetime = 0.45
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.local_coords = false
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.18
	proc.direction = n
	proc.spread = 65.0
	proc.initial_velocity_min = 2.2
	proc.initial_velocity_max = 5.5
	proc.gravity = Vector3(0.0, -12.0, 0.0)
	proc.damping_min = 2.0
	proc.damping_max = 4.0
	proc.scale_min = 0.18
	proc.scale_max = 0.45
	burst.process_material = proc
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.68, 0.55, 0.40, 0.92)
	mat.render_priority = 2
	quad.material = mat
	burst.draw_pass_1 = quad
	parent.add_child(burst)
	burst.global_position = at + n * 0.10
	burst.emitting = true
	var tree := parent.get_tree()
	if tree != null:
		tree.create_timer(BURST_LIFE).timeout.connect(burst.queue_free)


static func _make_shard_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var sides := rng.randi_range(5, 7)
	var rx := rng.randf_range(0.24, 0.46)
	var rz := rng.randf_range(0.22, 0.42)
	var ry := rng.randf_range(0.24, 0.48)
	if rng.randf() < 0.35:
		rx *= 1.55
		ry *= 1.25
		rz *= 0.65
	var top := Vector3(rng.randf_range(-0.14, 0.14) * rx, ry * rng.randf_range(0.85, 1.05), rng.randf_range(-0.14, 0.14) * rz)
	var bottom := Vector3(rng.randf_range(-0.14, 0.14) * rx, -ry * rng.randf_range(0.75, 1.0), rng.randf_range(-0.14, 0.14) * rz)
	var ring: Array[Vector3] = []
	for i in sides:
		var ang := TAU * float(i) / float(sides) + rng.randf_range(-0.16, 0.16)
		var rr := rng.randf_range(0.72, 1.14)
		ring.append(Vector3(cos(ang) * rx * rr, rng.randf_range(-0.16, 0.16) * ry, sin(ang) * rz * rr))
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var indices: Array[int] = []
	for i in sides:
		var j := (i + 1) % sides
		_append_flat_tri(verts, normals, uvs, indices, top, ring[i], ring[j])
		_append_flat_tri(verts, normals, uvs, indices, bottom, ring[j], ring[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _append_flat_tri(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		indices: Array[int], p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	var n := (p2 - p0).cross(p1 - p0)
	if n.length_squared() < 1e-10:
		return
	var centroid := (p0 + p1 + p2) / 3.0
	if n.dot(centroid) < 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
		n = -n
	n = n.normalized()
	var base := verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	uvs.append(Vector2(0.5, 1.0))
	uvs.append(Vector2(0.5, 1.0))
	uvs.append(Vector2(0.5, 1.0))
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
