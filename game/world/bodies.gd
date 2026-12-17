class_name Bodies
extends Node
## Single-fragment-per-body layer over VoxelWorld: every torn or spawned VoxelFragment gets one RigidBody3D with
## contact monitoring, `kept` membership, split handling, burn-out retirement, and brittle shatter on hard blows.

const SETTLE := 4.0 ## physics steps of its own weight a body may land with and not be a blow (about 0.65 m/s)
const BLAST_IMPULSE := 4000.0 ## N*s at the centre of a world explosion
const BLAST_SPEED := 12.0 ## m/s it may give a body at most

signal body_made(body: RigidBody3D, fragment: VoxelFragment)
signal body_gone(body: RigidBody3D) ## emitted before the body is freed
signal touched(body: RigidBody3D, other: Node, point: Vector3, impulse: float) ## N*s, per new contact

@export var world: VoxelWorld
@export var parent: Node ## where bodies are added; defaults to world's parent

var _fragment: Dictionary = {} ## RigidBody3D -> VoxelFragment
var _body: Dictionary = {} ## VoxelFragment -> RigidBody3D
var _mesh: Dictionary = {} ## RigidBody3D -> MeshInstance3D
var _touched: Dictionary = {} ## [body id, other id] -> [frame: int, hardest impulse: float]
var _brittle: float = INF


func _ready() -> void:
	world.fragment_changed.connect(_on_changed)
	world.fragment_split.connect(_on_split)
	world.fragment_burned_out.connect(_on_burned_out)
	world.exploded.connect(_on_exploded)
	world.loosened.connect(_on_loosened)
	if world.material_set:
		for d: VoxelMaterialDef in world.material_set.materials:
			if d and d.shatter_impulse > 0.0:
				_brittle = minf(_brittle, d.shatter_impulse)


## Returns the fragment owned by `body`, or null if `body` is not a fragment body.
func fragment_of(body: Object) -> VoxelFragment:
	return _fragment.get(body)


## Returns the body simulating `f`, or null if none.
func body_of(f: VoxelFragment) -> RigidBody3D:
	return _body.get(f)


## Returns all live bodies managed by this layer.
func all() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for b: RigidBody3D in _fragment:
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			out.append(b)
	return out


## Tears a spherical piece out of terrain and wraps it in a body.
func tear_sphere(center: Vector3, radius: float, power := 0) -> RigidBody3D:
	return make(world.tear_sphere(center, radius, power))


## Tears a box piece out of terrain and wraps it in a body.
func tear_box(xf: Transform3D, half: Vector3, power := 0) -> RigidBody3D:
	return make(world.tear_box(xf, half, power))


## Builds and tears out a loose spherical body of `material` at `at` without leaving terrain behind.
func spawn(at: Vector3, radius: float, material: int) -> RigidBody3D:
	var rb := clampf(radius, 0.50, 7.0)
	var rt := minf(rb + 0.70, 8.0)
	var spot: Variant = _clear_spawn_spot(at, rt * 1.25 + 0.5)
	if not (spot is Vector3):
		return null
	var p := spot as Vector3
	var built := world.build_sphere(p, rb, material)
	if not built.get("changed", false):
		return null
	var f := world.tear_sphere(p, rt, 255)
	if f == null:
		world.dig_sphere(p, rb + 0.6, 255)
		return null
	return make(f, at)


func _is_clear_air(p: Vector3, clearance: float) -> bool:
	if world.get_density(p) > 0.01:
		return false
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		if world.get_density(p + d * clearance) > 0.01 or world.get_density(p + d * (clearance * 0.5)) > 0.01:
			return false
	return true


func _clear_spawn_spot(at: Vector3, clearance: float) -> Variant:
	if _is_clear_air(at, clearance):
		return at
	for dy: float in [3.0, 6.0, 10.0, 16.0]:
		var cand := at + Vector3.UP * dy
		if _is_clear_air(cand, clearance):
			return cand
	for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var cand := at + dir * (clearance + 1.5) + Vector3.UP * 2.0
		if _is_clear_air(cand, clearance):
			return cand
	return null


## Creates and registers a RigidBody3D for `f` at `at` (or at the fragment's own center).
func make(f: VoxelFragment, at: Variant = null) -> RigidBody3D:
	if f == null:
		return null
	var b := RigidBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 1
	b.contact_monitor = true
	b.max_contacts_reported = 32
	b.add_to_group(&"kept")
	var host := parent if parent else world.get_parent()
	host.add_child(b)
	if at is Transform3D:
		b.global_transform = at
	elif at is Vector3:
		b.global_transform = Transform3D(world.global_basis.orthonormalized(), at)
	else:
		b.global_transform = Transform3D(world.global_basis.orthonormalized(), f.get_center())
	var m := MeshInstance3D.new()
	m.name = &"VoxelMesh"
	m.mesh = f.get_mesh()
	m.material_override = world.get_fragment_material()
	b.add_child(m)
	_mesh[b] = m
	_fragment[b] = f
	_body[f] = b
	world.track_fragment(f, b)
	f.update_body(b, true)
	b.tree_exiting.connect(_forget.bind(b))
	body_made.emit(b, f)
	return b


func _physics_process(_dt: float) -> void:
	for b: RigidBody3D in _fragment.keys():
		if not is_instance_valid(b) or b.is_queued_for_deletion() or b.sleeping:
			continue
		var s := PhysicsServer3D.body_get_direct_state(b.get_rid())
		if s == null or s.get_contact_count() == 0:
			continue
		_process_contacts(b, s)


func _process_contacts(b: RigidBody3D, s: PhysicsDirectBodyState3D) -> void:
	var by_other: Dictionary = {} ## other Node -> [impulse_sum: Vector3, best_point: Vector3, best_mag_sq: float]
	for i in s.get_contact_count():
		var other := s.get_contact_collider_object(i) as Node
		if other == null:
			continue
		var imp := s.get_contact_impulse(i)
		var mag_sq := imp.length_squared()
		var pt := s.get_contact_collider_position(i)
		var acc: Array = by_other.get(other, [])
		if acc.is_empty():
			by_other[other] = [imp, pt, mag_sq]
		else:
			acc[0] = (acc[0] as Vector3) + imp
			if mag_sq > acc[2]:
				acc[1] = pt
				acc[2] = mag_sq
	for other: Node in by_other:
		if not is_instance_valid(b) or not _fragment.has(b):
			return
		var acc: Array = by_other[other]
		_on_contact(b, other, acc[1], (acc[0] as Vector3).length())


func _on_contact(b: RigidBody3D, other: Node, point: Vector3, j: float) -> void:
	var key := [b.get_instance_id(), other.get_instance_id()]
	var now := Engine.get_physics_frames()
	var was: Array = _touched.get(key, [-100, 0.0])
	var fresh := now - int(was[0]) >= 6
	if _touched.size() > 4096:
		_touched.clear()
	_touched[key] = [now, j if fresh else maxf(float(was[1]), j)]
	if not fresh and j <= float(was[1]) * 1.5:
		return
	touched.emit(b, other, point, j)
	if _brittle == INF:
		return
	var blow := j - SETTLE * minf(_weight(b), _weight(other as RigidBody3D))
	if blow < _brittle:
		return
	var f: VoxelFragment = _fragment.get(b)
	if f:
		f.impact(point, blow)
	if other == world:
		world.impact(point, blow)


func _on_changed(f: VoxelFragment, result: Dictionary) -> void:
	var b: RigidBody3D = _body.get(f)
	if b == null or not is_instance_valid(b):
		return
	if result.get("empty", false):
		_retire(b)
		return
	var m: MeshInstance3D = _mesh.get(b)
	if m:
		m.mesh = f.get_mesh()
	f.update_body(b, true)
	b.sleeping = false


func _on_split(f: VoxelFragment, pieces: Array) -> void:
	var b0: RigidBody3D = _body.get(f)
	if b0 == null or not is_instance_valid(b0):
		for piece: VoxelFragment in pieces:
			world.release_fragment(piece)
		return
	var state := PhysicsServer3D.body_get_direct_state(b0.get_rid())
	var xf := b0.global_transform
	for piece: VoxelFragment in pieces:
		if piece.get_collision_boxes().is_empty():
			world.release_fragment(piece)
			continue
		var b := make(piece, xf)
		b.collision_layer = b0.collision_layer
		b.collision_mask = b0.collision_mask
		b.gravity_scale = b0.gravity_scale
		b.linear_damp = b0.linear_damp
		b.angular_damp = b0.angular_damp
		b.continuous_cd = b0.continuous_cd
		if state:
			b.linear_velocity = state.get_velocity_at_local_position(xf.basis * piece.get_center_of_mass())
			b.angular_velocity = state.angular_velocity
		else:
			b.linear_velocity = b0.linear_velocity
			b.angular_velocity = b0.angular_velocity


func _on_burned_out(f: VoxelFragment) -> void:
	var b: RigidBody3D = _body.get(f)
	if b and is_instance_valid(b):
		_retire(b)


func _on_loosened(fragments: Array) -> void:
	for f: VoxelFragment in fragments:
		make(f)


func _on_exploded(center: Vector3, radius: float, _result: Dictionary) -> void:
	var ball := SphereShape3D.new()
	ball.radius = radius * 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = center
	var seen := {}
	for hit in Steam.rigid_hits(world.get_world_3d().direct_space_state, q):
		var b := hit.collider as RigidBody3D
		if b == null or seen.has(b) or b.freeze:
			continue
		seen[b] = true
		var s := PhysicsServer3D.body_get_direct_state(b.get_rid())
		var com := b.global_position + (s.center_of_mass if s else Vector3.ZERO)
		var d := com - center
		var j := minf(BLAST_IMPULSE * clampf(1.0 - d.length() / (radius * 1.5), 0.1, 1.0), BLAST_SPEED * b.mass)
		b.sleeping = false
		b.apply_central_impulse((d.normalized() if d.length() > 0.01 else Vector3.UP) * j)


func _retire(b: RigidBody3D) -> void:
	var f: VoxelFragment = _fragment.get(b)
	if f == null:
		return
	body_gone.emit(b)
	world.release_fragment(f)
	_forget(b)
	b.queue_free()


func _forget(b: RigidBody3D) -> void:
	var f: VoxelFragment = _fragment.get(b)
	if f:
		_body.erase(f)
		if is_instance_valid(world):
			world.untrack_fragment(f)
	_fragment.erase(b)
	_mesh.erase(b)


## Returns the impulse in N*s of one physics step of `b`'s weight, or unlimited for static/frozen bodies.
static func _weight(b: RigidBody3D) -> float:
	if b == null or b.freeze:
		return 1e30
	return b.mass * b.gravity_scale * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) / Engine.physics_ticks_per_second
