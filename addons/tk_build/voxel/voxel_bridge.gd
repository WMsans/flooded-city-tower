class_name VoxelBridge
extends Node
## Joins tk_build to a dk_voxel VoxelWorld: every torn VoxelFragment becomes a part, and what happens to its voxels
## happens to the build. Carving, burning and shattering re-collide and re-weigh the part; a piece cut off becomes a
## part of its own, bonded to whatever it still touches; a bond whose voxels are gone lets go, so a tower cut through
## falls; a part carved or burnt to nothing leaves. The devices act on voxels: flames heat, shock emitters charge,
## time bombs carve, and fire lifts a Balloon and sets off a TimeBomb. Hard blows shatter what is brittle.
##
## Add one, set `world`, and make parts with tear_sphere / tear_box / make_part. Nothing here names a dk_voxel class,
## so tk_build still loads without that addon.

const SETTLE := 4.0 ## physics steps of its own weight a body may land with and not be a blow (about 0.65 m/s)

signal part_made(part: RigidBody3D, fragment: RefCounted)
signal part_gone(part: RigidBody3D) ## carved or burnt away; its body is freed after this
signal part_split(part: RigidBody3D, pieces: Array[RigidBody3D])

@export var world: Node3D ## a VoxelWorld
@export var bonds: BondServer ## found in the bond_server group when empty
@export var hand: UltraHand ## optional: what it pins to terrain lets go when that contact is dug away
@export var parts_parent: Node ## where new parts go; the world's parent when empty
@export var refresh_interval := 0.1 ## seconds between re-collisions of parts that changed; a split never waits
@export var refresh_budget_ms := 1.5 ## main-thread time a frame for rewriting their shapes; the rest waits a frame
@export var check_budget_ms := 1.0 ## main-thread time a frame for checking that changed parts still touch their bonds
@export_group("Devices")
@export var flame_heat := 800.0 ## degrees a FlameEmitter holds its cone at
@export var shock_charge := 1.0
@export var bomb_dig := 0.5 ## a TimeBomb's hole, as a share of its blast radius
@export var bomb_power := 2 ## dig power of that hole
@export_group("Blasts")
@export var blast_impulse := 4000.0 ## N*s at the centre of a world explosion
@export var blast_speed := 12.0 ## m/s it may give a body at most

var _fragment := {} # part -> VoxelFragment
var _part := {} # VoxelFragment -> part
var _mesh := {} # part -> MeshInstance3D
var _dirty := {} # parts whose collision is stale
var _urgent := false
var _dead: Array[RigidBody3D] = []
var _check: Array[RigidBody3D] = [] # changed parts whose bonds may have let go
var _queued := {} # the same as a set
var _cut := [] # bond pairs to drop at the next flush
var _join := [] # bond pairs to add
var _grounded := {} # parts pinned to terrain they touched
var _since := 0.0
var _since_cut := -0.05 # out of step with the refresh, so one frame does not pay for both
var _slow := 0.0
var _flames := {} # FlameEmitter -> element ids
var _wired := {} # devices whose signals are connected
var _touched := {} # [part id, other id] -> Vector2i(the frame they last touched, the hardest impulse of that touch)
var _brittle := INF # the smallest blow that shatters anything
var _own_blast := false


func _ready() -> void:
	if bonds == null:
		bonds = get_tree().get_first_node_in_group(&"bond_server")
	world.fragment_changed.connect(_on_changed)
	world.fragment_split.connect(_on_split)
	world.fragment_burned_out.connect(_on_burned_out)
	world.terrain_edited.connect(_on_terrain_edited)
	world.exploded.connect(_on_exploded)
	bonds.part_contact.connect(_on_contact)
	bonds.max_contacts = maxi(bonds.max_contacts, 32)
	if hand:
		hand.anchored.connect(func(p: RigidBody3D, _o: Node3D, _at: Vector3, _n: Vector3) -> void: anchor(p))
	if world.material_set:
		for d in world.material_set.materials:
			if d and d.shatter_impulse > 0.0:
				_brittle = minf(_brittle, d.shatter_impulse)


func fragment_of(part: RigidBody3D) -> RefCounted:
	return _fragment.get(part)


func part_of(fragment: RefCounted) -> RigidBody3D:
	return _part.get(fragment)


## Tear a part out of the terrain, where it stands. Null when there was nothing to take.
func tear_sphere(center: Vector3, radius: float, power := 0) -> RigidBody3D:
	return make_part(world.tear_sphere(center, radius, power))


func tear_box(xf: Transform3D, half: Vector3, power := 0) -> RigidBody3D:
	return make_part(world.tear_box(xf, half, power))


## A part for a fragment, at its own place or at `at`. With `body`, that body becomes the part.
func make_part(fragment: RefCounted, at: Variant = null, body: RigidBody3D = null) -> RigidBody3D:
	if fragment == null:
		return null
	var b := body if body else RigidBody3D.new()
	if not b.is_inside_tree():
		(parts_parent if parts_parent else world.get_parent()).add_child(b)
	b.global_transform = at if at != null else Transform3D(world.global_basis.orthonormalized(), fragment.get_center())
	var m := MeshInstance3D.new()
	m.name = &"VoxelMesh"
	m.mesh = fragment.get_mesh()
	m.material_override = world.get_fragment_material()
	b.add_child(m)
	_mesh[b] = m
	_fragment[b] = fragment
	_part[fragment] = b
	world.track_fragment(fragment, b)
	fragment.update_body(b, true)
	if _brittle < INF:
		bonds.watch_contacts(b, true)
	b.tree_exiting.connect(_forget.bind(b))
	part_made.emit(b, fragment)
	return b


## Pin a part to the world (BondServer.set_anchored). A part resting on terrain lets go once that terrain, or the
## part's own foot, is dug away; one pinned in mid-air, or to something else, stays until set_anchored(part, false).
func anchor(part: RigidBody3D) -> void:
	bonds.set_anchored(part, true)
	if _fragment.has(part) and world.is_fragment_grounded(_fragment[part]):
		_grounded[part] = true


func _physics_process(dt: float) -> void:
	_since += dt
	_since_cut += dt
	_slow += dt
	_run_devices(dt)
	if _slow >= 0.25:
		_slow = 0.0
		_run_fires()
	_run_checks()
	_flush()


# ---- what the voxels did ----

func _on_changed(fragment: RefCounted, result: Dictionary) -> void:
	var p: RigidBody3D = _part.get(fragment)
	if p == null:
		return
	if result.get("empty", false):
		_dead.append(p)
		return
	_mesh[p].mesh = fragment.get_mesh()
	_dirty[p] = true
	_queue_check(p)


func _on_burned_out(fragment: RefCounted) -> void:
	var p: RigidBody3D = _part.get(fragment)
	if p:
		_dead.append(p)


func _on_split(fragment: RefCounted, pieces: Array) -> void:
	var p: RigidBody3D = _part.get(fragment)
	if p == null:
		for f: RefCounted in pieces:
			world.release_fragment(f)
		return
	var island := bonds.body_of(p)
	var state := PhysicsServer3D.body_get_direct_state(island.get_rid())
	var near := bonds.get_bonds(p)
	# Where the part's node is, not where its island is: the nodes of its neighbours lag the island alike, and it is
	# against those that the piece is tested.
	var seen := p.global_transform
	var made: Array[RigidBody3D] = []
	for f: RefCounted in pieces:
		if f.get_collision_boxes().is_empty():
			world.release_fragment(f)
			continue
		var b := RigidBody3D.new()
		b.collision_layer = p.collision_layer
		b.collision_mask = p.collision_mask
		b.gravity_scale = p.gravity_scale
		b.linear_damp = p.linear_damp
		b.angular_damp = p.angular_damp
		b.continuous_cd = p.continuous_cd
		make_part(f, seen, b)
		made.append(b)
		for n: RigidBody3D in near:
			if _touches(b, n):
				_join.append([b, n])
		if p.freeze and _grounded.has(p) and world.is_fragment_grounded(f):
			anchor(b)
		b.global_transform = bonds.get_part_transform(p)
		if not b.freeze and state:
			b.linear_velocity = state.get_velocity_at_local_position(b.global_position - island.global_position)
			b.angular_velocity = island.angular_velocity
	_queue_check(p)
	_dirty[p] = true
	_urgent = true # the pieces are bodies now: the part must give their place up this frame
	if not made.is_empty():
		part_split.emit(p, made)


func _on_terrain_edited(aabb: AABB, _result: Dictionary) -> void:
	var near := aabb.grow(world.cell_size * 2.0)
	for p: RigidBody3D in _grounded:
		var m: MeshInstance3D = _mesh[p]
		if (m.global_transform * m.get_aabb()).intersects(near):
			_queue_check(p)


## A handful of parts a frame, within the budget: is each bond, and a pin to the ground, still held by voxels?
func _run_checks() -> void:
	var until := Time.get_ticks_usec() + int(check_budget_ms * 1000.0)
	while not _check.is_empty():
		var p: RigidBody3D = _check.pop_front()
		_queued.erase(p)
		if is_instance_valid(p) and _fragment.has(p):
			for n: RigidBody3D in bonds.get_bonds(p):
				if not _touches(p, n):
					_cut.append([p, n])
			if _grounded.has(p) and not world.is_fragment_grounded(_fragment[p]):
				_grounded.erase(p)
				bonds.set_anchored(p, false)
		if Time.get_ticks_usec() >= until:
			return


func _queue_check(p: RigidBody3D) -> void:
	if not _queued.has(p):
		_queued[p] = true
		_check.append(p)


## Two parts in contact: voxels against voxels, or voxels against the shapes of an ordinary part (a device).
func _touches(a: RigidBody3D, b: RigidBody3D) -> bool:
	var fa: RefCounted = _fragment.get(a)
	var fb: RefCounted = _fragment.get(b)
	if fa and fb:
		return world.fragments_touch(fa, fb)
	if fa == null and fb == null:
		return true # none of our business
	var f := fa if fa else fb
	var other := b if fa else a
	var cell: float = world.cell_size
	for o in other.get_shape_owners():
		for i in other.shape_owner_get_shape_count(o):
			var box := other.shape_owner_get_shape(o, i).get_debug_mesh().get_aabb().grow(cell * 0.3)
			var n := Vector3i((box.size / (cell * 0.5)).ceil()).clampi(1, 12)
			var xf := other.global_transform * other.shape_owner_get_transform(o)
			for x in n.x + 1:
				for y in n.y + 1:
					for z in n.z + 1:
						if f.get_density(xf * (box.position + box.size * Vector3(x, y, z) / Vector3(n))) >= 0.5:
							return true
	return false


func _flush() -> void:
	if _urgent or _since_cut >= refresh_interval:
		_flush_bonds()
		_since_cut = 0.0
	if _dirty.is_empty() or (_since < refresh_interval and not _urgent):
		return
	var until := Time.get_ticks_usec() + int(refresh_budget_ms * 1000.0)
	var parts := []
	for p: Variant in _dirty.keys():
		_dirty.erase(p)
		if is_instance_valid(p) and _fragment.has(p):
			_fragment[p].update_body(p, true)
			parts.append(p)
			if Time.get_ticks_usec() >= until and not _urgent:
				break
	bonds.refresh_parts(parts)
	_urgent = false
	if _dirty.is_empty():
		_since = 0.0 # else the rest goes on next frame


func _flush_bonds() -> void:
	if not _dead.is_empty():
		for p in _dead:
			if is_instance_valid(p):
				for n: RigidBody3D in bonds.get_bonds(p):
					_cut.append([p, n])
	if not _cut.is_empty():
		bonds.unbond_pairs(_cut.filter(_both_valid)) # every cut in one regroup
		_cut.clear()
	if not _join.is_empty():
		bonds.bond_all(_join.filter(_both_valid))
		_join.clear()
	for p in _dead:
		if is_instance_valid(p) and _fragment.has(p):
			part_gone.emit(p)
			world.release_fragment(_fragment[p])
			_forget(p)
			p.queue_free()
	_dead.clear()


static func _both_valid(pair: Array) -> bool:
	return is_instance_valid(pair[0]) and is_instance_valid(pair[1])


func _forget(p: RigidBody3D) -> void:
	_part.erase(_fragment.get(p))
	for d: Dictionary in [_fragment, _mesh, _dirty, _grounded, _queued]:
		d.erase(p)


# ---- what the devices do ----

func _run_devices(_dt: float) -> void:
	for d: TkDevice in get_tree().get_nodes_in_group(&"tk_device"):
		if not _wired.has(d):
			_wired[d] = true
			if not d.tree_exiting.is_connected(_unwire.bind(d)):
				d.tree_exiting.connect(_unwire.bind(d))
				if d is ShockEmitter:
					d.pulsed.connect(_on_pulsed.bind(d))
				elif d is TimeBomb:
					d.detonated.connect(_on_detonated.bind(d))
				elif d is Cannon:
					d.fired.connect(func(ball: RigidBody3D) -> void: bonds.watch_contacts(ball, true))
		if d is FlameEmitter:
			_flame(d)


func _unwire(d: TkDevice) -> void:
	_wired.erase(d)
	_douse(d)


func _flame(d: FlameEmitter) -> void:
	if not d.active or d.part == null:
		_douse(d)
		return
	var fwd := -d.part.global_basis.z.normalized()
	var fresh := not _flames.has(d)
	if fresh:
		_flames[d] = []
	for i in 3: # three balls along the cone
		var along: float = d.range * (0.25 + 0.3 * i)
		var at := Transform3D(Basis(), d.part.global_position + fwd * along)
		if fresh:
			_flames[d].append(world.add_element_sphere(at.origin, maxf(0.4, along * tan(deg_to_rad(d.angle)) * 0.6),
				{"temperature": flame_heat, "fire_strength": 1.0}, 1e9))
		else:
			world.move_element(_flames[d][i], at)


func _douse(d: TkDevice) -> void:
	for id: int in _flames.get(d, []):
		world.remove_element(id)
	_flames.erase(d)


func _on_pulsed(d: ShockEmitter) -> void:
	world.add_element_sphere(d.part.global_position, d.radius, {"charge": shock_charge}, 0.15, 20.0)


func _on_detonated(at: Vector3, d: TimeBomb) -> void:
	_own_blast = true # it has thrown the bodies itself
	world.explode(at, d.radius * bomb_dig, bomb_power)
	_own_blast = false


## Four times a second: burning voxels under a Balloon heat it, and beside a TimeBomb set it off.
func _run_fires() -> void:
	for d: TkDevice in _wired:
		if d.part == null:
			continue
		if d is Balloon:
			var at: Vector3 = d.part.global_position + d.part.global_basis.y.normalized() * d.envelope
			var r: float = d.fire_area.x
			d.fire_near = not world.get_burning_points(AABB(at - Vector3(r, d.fire_area.y, r), Vector3(r * 2.0, d.fire_area.y, r * 2.0)), 1).is_empty()
		elif d is TimeBomb and not d.exploded:
			if not world.get_burning_points(AABB(d.part.global_position - Vector3.ONE, Vector3.ONE * 2.0), 1).is_empty():
				d.explode()


func _on_exploded(center: Vector3, radius: float, _result: Dictionary) -> void:
	if _own_blast:
		return
	var ball := SphereShape3D.new()
	ball.radius = radius * 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = center
	var seen := {}
	for hit in TkDevice.rigid_hits(world.get_world_3d().direct_space_state, q): # terrain can fill 64 hits
		var b := hit.collider as RigidBody3D
		if b == null or seen.has(b) or b.freeze:
			continue
		seen[b] = true
		var com := b.global_position + PhysicsServer3D.body_get_direct_state(b.get_rid()).center_of_mass
		var d := com - center
		var j := minf(blast_impulse * clampf(1.0 - d.length() / (radius * 1.5), 0.1, 1.0), blast_speed * b.mass)
		b.sleeping = false
		b.apply_central_impulse((d.normalized() if d.length() > 0.01 else Vector3.UP) * j)


## A blow shatters brittle material at the point: the part's own, what it hit, and the terrain. The weight two bodies
## rest on each other with is no blow, and a touch counts again only when it is struck harder than before.
func _on_contact(part: RigidBody3D, other: Node, point: Vector3, _normal: Vector3, impulse: Vector3) -> void:
	if _brittle == INF:
		return
	var j := impulse.length()
	var key := [part.get_instance_id(), other.get_instance_id()]
	var now := Engine.get_physics_frames()
	var was: Vector2i = _touched.get(key, Vector2i(-100, 0)) # the frame it last touched, and the hardest of this touch
	var fresh := now - was.x >= 6
	if _touched.size() > 4096:
		_touched.clear()
	_touched[key] = Vector2i(now, int(j) if fresh else maxi(was.y, int(j)))
	if not fresh and j < was.y * 1.5:
		return
	j -= SETTLE * minf(_weight(bonds.body_of(part)), _weight(other as RigidBody3D))
	if j < _brittle:
		return
	for f: RefCounted in world.get_fragments_in(AABB(point - Vector3.ONE * 0.5, Vector3.ONE)):
		f.impact(point, j)
	world.impact(point, j)


## What a body presses on another with in one physics step, N*s; unlimited for what cannot be pushed.
static func _weight(b: RigidBody3D) -> float:
	if b == null or b.freeze:
		return 1e30
	return b.mass * b.gravity_scale * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) / Engine.physics_ticks_per_second
