class_name FreezeWeld
extends Node
## Two frosted surfaces touching are one: their pieces bond, and let go when the frost melts. Looked for every CHECK
## seconds among frosted pieces (pieces at rest sleep, and report no touches). A build with the Core in it is frozen
## only to one that is anchored: ice never makes the Core carryable.

const FROZEN := 0.5 ## frost that welds
const THAWED := 0.3 ## and below which it lets go
const CHECK := 0.5

var city: CityWorld
var welds: Array = [] ## [a, b]
var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock > 0.0:
		return
	_clock = CHECK
	var still: Array = []
	for w: Array in welds:
		if not is_instance_valid(w[0]) or not is_instance_valid(w[1]):
			continue
		if frost_of(w[0]) >= THAWED and frost_of(w[1]) >= THAWED:
			still.append(w)
		else:
			city.bonds.unbond_pair(w[0], w[1]) # the ice melted
	welds = still
	var cold: Array[RigidBody3D] = []
	for p in city.parts.get_children():
		if p is RigidBody3D and city.bridge.fragment_of(p) and frost_of(p) >= FROZEN:
			cold.append(p)
	for i in cold.size():
		for j in range(i + 1, cold.size()):
			var a := cold[i]
			var b := cold[j]
			if _welded(a, b) or city.bonds.body_of(a) == city.bonds.body_of(b) or not _may(a, b) or not _may(b, a):
				continue
			if city.world.fragments_touch(city.bridge.fragment_of(a), city.bridge.fragment_of(b)):
				welds.append([a, b])
				Budget.ask(&"weld", func() -> void:
					if is_instance_valid(a) and is_instance_valid(b):
						city.bonds.bond(a, b))


## The most frost round a piece's middle: one point can fall between the cells of a thin piece.
func frost_of(p: RigidBody3D) -> float:
	var f: VoxelFragment = city.bridge.fragment_of(p)
	if f == null:
		return 0.0
	var most := 0.0
	for d: Vector3 in [Vector3.ZERO, Vector3.UP * 0.15, Vector3.DOWN * 0.15, Vector3.LEFT * 0.15, Vector3.RIGHT * 0.15]:
		most = maxf(most, f.get_chemistry(p.global_position + d).get("frost", 0.0))
	return most


## The Core's build freezes only to an anchored one.
func _may(a: RigidBody3D, b: RigidBody3D) -> bool:
	if not city.bonds.build_has_meta(a, &"tk_unliftable"):
		return true
	for p: RigidBody3D in city.bonds.get_parts(b):
		if city.bonds.is_anchored(p):
			return true
	return false


func _welded(a: RigidBody3D, b: RigidBody3D) -> bool:
	for w: Array in welds:
		if (w[0] == a and w[1] == b) or (w[0] == b and w[1] == a):
			return true
	return false
