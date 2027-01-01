class_name TerrainDebris
extends Node3D
## Pool of physical collectible voxel shards spawned when terrain is dug, plus shared shard meshes/materials.

const DEBRIS_LAYER := 8
const MAX_PIECES := 240
const DESPAWN_SECONDS := 45.0
const SHARD_VARIANTS := 10
const FLOAT_DESPAWN_SECONDS := 90.0 ## larger floating chunks linger long enough to sail over and harvest
const FLOAT_PARTS_MIN := 2 ## shards in one floating chunk
const FLOAT_PARTS_MAX := 4
const FLOAT_SCALE_MIN := 1.55 ## per-shard size multiplier on the base shard mesh
const FLOAT_SCALE_MAX := 2.05
const SHARD_VOLUME := 0.05 ## m3 of one unscaled shard, for sizing a floating chunk's mass from material density

@export var world: VoxelWorld

var _meshes: Array[ArrayMesh] = []
var _shapes: Array[Shape3D] = []
var _materials: Dictionary = {} ## material_id: int -> StandardMaterial3D
var _pieces: Array[RigidBody3D] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_ensure_variants()


## Makes floating chunks' part counts and shapes repeat for a run seed.
func seed_for(run_seed: int) -> void:
	_rng.seed = hash(["terrain_debris", run_seed])


func shard_mesh(index: int) -> Mesh:
	_ensure_variants()
	return _meshes[posmod(index, _meshes.size())]


func shard_shape(index: int) -> Shape3D:
	_ensure_variants()
	return _shapes[posmod(index, _shapes.size())]


func material_color(material_id: int) -> Color:
	var resolved_id := material_id
	var resolved_def: VoxelMaterialDef = null
	var mat_set := world.material_set if world else null
	if mat_set and not mat_set.materials.is_empty():
		var idx := material_id if material_id >= 0 and material_id < mat_set.materials.size() else 0
		var d: VoxelMaterialDef = mat_set.materials[idx]
		if d and d.inner_material >= 0 and d.inner_material < mat_set.materials.size():
			resolved_id = d.inner_material
			resolved_def = mat_set.materials[d.inner_material]
		else:
			resolved_def = d
	return Mat.color(resolved_id, resolved_def, Color(0.75, 0.72, 0.68))


func shard_material(material_id: int) -> Material:
	if _materials.has(material_id):
		return _materials[material_id]
	var mat := StandardMaterial3D.new()
	var mat_set := world.material_set if world else null
	if mat_set:
		var defs := mat_set.materials
		if not defs.is_empty():
			var idx := material_id if material_id >= 0 and material_id < defs.size() else 0
			var d: VoxelMaterialDef = defs[idx]
			if d and d.inner_material >= 0 and d.inner_material < defs.size():
				d = defs[d.inner_material]
			if d:
				mat.albedo_color = d.color_a.lerp(d.color_b, 0.5)
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3.ONE * d.pattern_scale
				mat.roughness = d.roughness
				mat.metallic = d.metallic
				if d.albedo:
					mat.albedo_texture = d.albedo
				if d.normal:
					mat.normal_enabled = true
					mat.normal_texture = d.normal
				if d.roughness_map:
					mat.roughness_texture = d.roughness_map
	_materials[material_id] = mat
	return mat


func piece_count() -> int:
	_prune_pieces()
	return _pieces.size()


func spawn_piece(at: Vector3, material_id: int, vel := Vector3.ZERO) -> RigidBody3D:
	_ensure_variants()
	_prune_pieces()
	while _pieces.size() >= MAX_PIECES:
		var oldest: RigidBody3D = _pieces.pop_front()
		if is_instance_valid(oldest) and not oldest.is_queued_for_deletion():
			oldest.queue_free()

	var variant := _rng.randi() % _meshes.size()
	var body := RigidBody3D.new()
	body.collision_layer = DEBRIS_LAYER
	body.collision_mask = 1 | DEBRIS_LAYER
	body.mass = 4.0
	body.linear_velocity = vel
	body.set_meta(&"terrain_piece", true)
	body.set_meta(&"material_id", material_id)
	body.set_meta(&"piece_value", 1)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _meshes[variant]
	mesh_inst.material_override = shard_material(material_id)
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.shape = _shapes[variant]
	body.add_child(col)

	var timer := Timer.new()
	timer.wait_time = DESPAWN_SECONDS
	timer.one_shot = true
	timer.autostart = true
	timer.timeout.connect(body.queue_free)
	body.add_child(timer)

	add_child(body)
	body.global_position = at
	body.rotation = Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
	body.reset_physics_interpolation()
	_pieces.append(body)
	return body


## A larger multi-shard buoyant chunk for open water: a compound body of 2-4 scaled shards. Its material value is
## the number of shards in it, so harvesting one pays for a bigger piece. Mass follows the material's density.
func spawn_floating(at: Vector3, material_id: int, vel := Vector3.ZERO, parts := 0,
		despawn := FLOAT_DESPAWN_SECONDS) -> RigidBody3D:
	_ensure_variants()
	_prune_pieces()
	while _pieces.size() >= MAX_PIECES:
		var oldest: RigidBody3D = _pieces.pop_front()
		if is_instance_valid(oldest) and not oldest.is_queued_for_deletion():
			oldest.queue_free()

	var count := clampi(parts if parts > 0 else _rng.randi_range(FLOAT_PARTS_MIN, FLOAT_PARTS_MAX), 1, 8)
	var body := RigidBody3D.new()
	body.collision_layer = 1 | DEBRIS_LAYER # solid enough to stand on, shoot and bump into
	body.collision_mask = 1 | DEBRIS_LAYER
	body.linear_velocity = vel
	body.set_meta(&"terrain_piece", true)
	body.set_meta(&"material_id", material_id)
	body.set_meta(&"piece_value", count)
	body.set_meta(&"floating_chunk", true)

	var volume := 0.0
	var spin := _rng.randf() * TAU
	for i in count:
		var variant := _rng.randi() % _meshes.size()
		var s := _rng.randf_range(FLOAT_SCALE_MIN, FLOAT_SCALE_MAX)
		volume += SHARD_VOLUME * s * s * s
		var angle := spin + TAU * float(i) / float(count) + _rng.randf_range(-0.22, 0.22)
		var spread := 0.0 if count == 1 else _rng.randf_range(0.32, 0.48)
		var pos := Vector3(cos(angle) * spread, _rng.randf_range(-0.16, 0.16), sin(angle) * spread)
		var rot := Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU)
		var xf := Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3.ONE * s), pos)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _meshes[variant]
		mesh_inst.material_override = shard_material(material_id)
		mesh_inst.transform = xf
		body.add_child(mesh_inst)

		var col := CollisionShape3D.new()
		var shape := _shapes[variant].duplicate() as ConvexPolygonShape3D
		var points := PackedVector3Array()
		for point: Vector3 in shape.points:
			points.append(point * s)
		shape.points = points
		col.shape = shape
		col.transform = Transform3D(Basis.from_euler(rot), pos)
		body.add_child(col)

	body.mass = maxf(0.5, volume * _material_density(material_id))
	if despawn > 0.0:
		var timer := Timer.new()
		timer.wait_time = despawn
		timer.one_shot = true
		timer.autostart = true
		timer.timeout.connect(body.queue_free)
		body.add_child(timer)

	add_child(body)
	body.global_position = at
	body.rotation = Vector3(0.0, _rng.randf() * TAU, 0.0)
	body.reset_physics_interpolation()
	_pieces.append(body)
	return body


func _material_density(material_id: int) -> float:
	var mat_set := world.material_set if world else null
	if mat_set != null and material_id >= 0 and material_id < mat_set.materials.size():
		var def: VoxelMaterialDef = mat_set.materials[material_id]
		if def != null and def.density > 0.0:
			return def.density
	return 600.0


func burst(result: Dictionary, at: Vector3, force: float, radius: float) -> Array[RigidBody3D]:
	var spawned: Array[RigidBody3D] = []
	var removed: Dictionary = result.get("removed", {})
	for mat_key: Variant in removed:
		var vol := float(removed[mat_key])
		if vol <= 0.0:
			continue
		var mat_id := int(mat_key)
		var count := clampi(int(round(vol * 2.0)), 1, 8)
		for i in count:
			var dir := Vector3(
				_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-0.2, 1.0),
				_rng.randf_range(-1.0, 1.0)
			)
			if dir.length_squared() < 0.001:
				dir = Vector3.UP
			dir = dir.normalized()
			var offset := dir * _rng.randf_range(0.0, maxf(radius * 0.6, 0.1))
			var vel := dir * force * _rng.randf_range(0.6, 1.2) + Vector3.UP * (force * 0.45 + _rng.randf_range(0.5, 1.5))
			var piece := spawn_piece(at + offset, mat_id, vel)
			piece.angular_velocity = Vector3(
				_rng.randf_range(-8.0, 8.0),
				_rng.randf_range(-8.0, 8.0),
				_rng.randf_range(-8.0, 8.0)
			)
			spawned.append(piece)
	return spawned


func _prune_pieces() -> void:
	var write := 0
	for i in _pieces.size():
		var p := _pieces[i]
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			_pieces[write] = p
			write += 1
	_pieces.resize(write)


func _ensure_variants() -> void:
	if not _meshes.is_empty():
		return
	for i in SHARD_VARIANTS:
		var mesh := _build_shard_mesh(i)
		_meshes.append(mesh)
		_shapes.append(mesh.create_convex_shape())


static func _build_shard_mesh(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["terrain_shard_cut", variant])
	var sphere := SphereMesh.new()
	sphere.radial_segments = rng.randi_range(5, 7)
	sphere.rings = rng.randi_range(3, 4)
	sphere.radius = 0.28
	sphere.height = 0.56
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var aspect := Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.55, 1.0), rng.randf_range(0.8, 1.3))
	var cuts: Array[Plane] = []
	for _i in rng.randi_range(1, 3):
		var n := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized()
		cuts.append(Plane(n, rng.randf_range(0.08, 0.19)))
	var moved := {}
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		if not moved.has(key):
			var v := (verts[i] + Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * 0.14) * aspect
			for c in cuts:
				v -= c.normal * maxf(c.distance_to(v), 0.0)
			moved[key] = v
		verts[i] = moved[key]
	var max_len := 0.0
	for v in verts:
		max_len = maxf(max_len, v.length())
	var target := rng.randf_range(0.24, 0.32)
	var scale := target / maxf(max_len, 0.001)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.add_vertex(verts[i] * scale)
	st.generate_normals()
	return st.commit()
