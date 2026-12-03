class_name Support
## What holds a body up: every loose body under it, through contacts, welds and hinges, down to anchored structure or
## terrain. The hand uses it to refuse lifting what would lift you or the Core; buoyancy uses it to never float the Core.

const PROBE := 0.05 ## metres a body is tested down by
const MAX := 64 ## bodies in one chain at most
const UP := 0.5 ## a contact normal at least this upward is "resting on"

static var _params := PhysicsTestMotionParameters3D.new()
static var _result := PhysicsTestMotionResult3D.new()


## The loose bodies `body` rests on now: dynamic, not anchored. Each once.
static func below(body: PhysicsBody3D, bonds: BondServer) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	_params.from = body.global_transform
	_params.motion = Vector3.DOWN * PROBE
	_params.max_collisions = 32
	_params.margin = 0.01
	if not PhysicsServer3D.body_test_motion(body.get_rid(), _params, _result):
		return out
	for i in _result.get_collision_count():
		var other := _result.get_collider(i) as RigidBody3D
		if other and _result.get_collision_normal(i).y >= UP and _loose(other, bonds) and not out.has(other):
			out.append(other)
	return out


## Every loose body holding `start` up: a Player from what it stands on or hangs from, a body from what is under it.
## A set: {body: true}. Stops at anchored bodies and terrain.
static func chain(start: Node3D, bonds: BondServer) -> Dictionary:
	var seen := {}
	var todo: Array[RigidBody3D] = []
	if start is Player:
		var under := (start as Player).floor_collider() as RigidBody3D
		if under and _loose(under, bonds):
			todo.append(under)
	elif start is PhysicsBody3D:
		todo.append_array(below(start, bonds))
	while not todo.is_empty() and seen.size() < MAX:
		var b: RigidBody3D = todo.pop_back()
		if seen.has(b):
			continue
		for other in _build(b, bonds): # what it is welded or hinged to moves with it
			if not seen.has(other):
				seen[other] = true
				todo.append_array(below(other, bonds))
	return seen


## Stands, or hangs, on the foundation or on a build pinned to the world.
static func anchored_footing(player: Player, city: CityWorld) -> bool:
	var at := player.floor_contact()
	if at.is_empty():
		return false
	if at.collider is RigidBody3D:
		return city.bonds.is_anchored(at.collider)
	return city.foundation_aabb().grow(0.6).has_point(at.position)


static func _loose(b: RigidBody3D, bonds: BondServer) -> bool:
	return not b.freeze and not bonds.is_anchored(b)


## The bodies simulating `b`'s whole build: its island, and those hinged to it.
static func _build(b: RigidBody3D, bonds: BondServer) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = [b]
	for p: RigidBody3D in bonds.get_parts(b):
		var s := bonds.body_of(p)
		if s and not out.has(s):
			out.append(s)
	return out
