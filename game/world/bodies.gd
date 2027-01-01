class_name Bodies
extends Node
## Single-fragment-per-body layer over VoxelWorld: every torn or spawned VoxelFragment gets one RigidBody3D with
## contact monitoring, `kept` membership, split handling, burn-out retirement, and brittle shatter on hard blows.

const SETTLE := 4.0 ## physics steps of its own weight a body may land with and not be a blow (about 0.65 m/s)
const BLAST_IMPULSE := 4000.0 ## N*s at the centre of a world explosion
const BLAST_SPEED := 12.0 ## m/s it may give a body at most
const MAX_BODIES := 64 ## live fragment bodies past which spawn() makes room, or refuses
const ROOM := 40.0 ## metres from every player a body must be for spawn() to retire it to make room
const NUDGE_STEP := 0.25 ## m between the places spawn() tries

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
	world.terrain_detached.connect(_on_terrain_detached)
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


## A loose sphere of `material` at `at`, or the nearest spot within about its own diameter where it overlaps nothing.
## At MAX_BODIES it first retires the smallest body far from every player. Null when there is no such spot, or no
## room. Never touches terrain.
func spawn(at: Vector3, radius: float, material: int, exclude: Array[RID] = []) -> RigidBody3D:
	var r := clampf(radius, 0.5, 8.0)
	var p: Variant = _spot(at, r, exclude)
	if p == null or (_fragment.size() >= MAX_BODIES and not _make_room()):
		return null
	return make(world.spawn_sphere(p, r, material), p)


## Retires the smallest body more than ROOM from every player and stood on by none. False when there is none.
func _make_room() -> bool:
	var players := get_tree().get_nodes_in_group(&"player")
	var held := players.map(func(p: Player) -> Object: return p.floor_collider())
	var best: RigidBody3D = null
	var least := INF
	for b: RigidBody3D in _fragment:
		if not is_instance_valid(b) or b.is_queued_for_deletion() or held.has(b) \
				or players.any(func(p: Player) -> bool: return p.global_position.distance_to(b.global_position) <= ROOM):
			continue
		var v := (_fragment[b] as VoxelFragment).get_volume()
		if v < least:
			least = v
			best = b
	if best == null:
		return false
	_retire(best)
	return true


## The nearest place to `at`, within about a diameter, where a ball of radius `r` overlaps nothing; null if none.
func _spot(at: Vector3, r: float, exclude: Array[RID] = []) -> Variant:
	var reach := 2.0 * r + NUDGE_STEP # a diameter, and the slack two hulls need to come apart
	# ponytail: nearest spot by straight offset, so it can cross a wall thinner than the raft; path-check if that shows
	for i in ceili(reach / NUDGE_STEP) + 1:
		for x: int in [0, -1, 1]:
			for y: int in [0, 1, -1]:
				for z: int in [0, -1, 1]:
					var d := Vector3(x, y, z)
					if (i == 0) != (d == Vector3.ZERO):
						continue
					var p := at + d.normalized() * minf(i * NUDGE_STEP, reach)
					if _fits(p, r, exclude):
						return p
	return null


## Whether a ball of radius `r` at `p` is clear of terrain (by density: far terrain has no collision) and of bodies.
func _fits(p: Vector3, r: float, exclude: Array[RID] = []) -> bool:
	if world.get_density(p) > 0.5:
		return false
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				if world.get_density(p + Vector3(x, y, z).normalized() * r) > 0.5:
					return false
	var ball := SphereShape3D.new()
	ball.radius = r
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), p)
	q.collision_mask = 1 | 2 | 4 # terrain and fragments, players; loose debris gets pushed aside
	q.exclude = exclude
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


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
	b.reset_physics_interpolation()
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


func _on_terrain_detached(fragment: VoxelFragment, edit_center: Vector3, _collapsible_id: StringName) -> void:
	var body := make(fragment)
	if body == null:
		return
	var mesh := fragment.get_mesh()
	if mesh == null:
		return
	var size := mesh.get_aabb().size
	if size.y > maxf(size.x, size.z) * 2.5:
		var dir := Vector3(body.global_position.x - edit_center.x, 0.0, body.global_position.z - edit_center.z)
		if dir.length_squared() < 1e-4:
			dir = Vector3.RIGHT
		else:
			dir = dir.normalized()
		body.angular_velocity = Vector3.UP.cross(dir) * 1.4
		body.linear_velocity = dir * 1.2


func _on_exploded(center: Vector3, radius: float, _result: Dictionary) -> void:
	var ball := SphereShape3D.new()
	ball.radius = radius * 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = center
	var seen := {}
	for hit in Geyser.rigid_hits(world.get_world_3d().direct_space_state, q):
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


## Emits body_gone, releases the fragment, removes it from all tracking maps, and queues `body` for deletion.
func retire(body: RigidBody3D) -> void:
	if body != null and is_instance_valid(body):
		_retire(body)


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
