class_name FreezeWeld
extends Node
## Two frosted surfaces touching are one: their pieces bond, and let go when the frost melts. Looked for every CHECK
## seconds among frosted pieces (pieces at rest sleep, and report no touches). A build with the Core in it is frozen
## only to one that is anchored: ice never makes the Core carryable.

const FROZEN := 0.5 ## frost that welds
const THAWED := 0.3 ## and below which it lets go
const CHECK := 0.5
const CELL := 2.0 ## metres: the grid frosted pieces are sorted into

var city: CityWorld
var welds := {} ## the pair's key (see _key) -> [a, b]
var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock > 0.0:
		return
	_clock = CHECK
	for k: String in welds.keys():
		var w: Array = welds[k]
		if not is_instance_valid(w[0]) or not is_instance_valid(w[1]):
			welds.erase(k)
		elif frost_of(w[0]) < THAWED or frost_of(w[1]) < THAWED:
			city.bonds.unbond_pair(w[0], w[1]) # the ice melted
			welds.erase(k)
	var grid := {} # frosted pieces by CELL-sized cell: only neighbours are tried against each other
	for p in city.parts.get_children():
		if p is RigidBody3D and city.bridge.fragment_of(p) and frost_of(p) >= FROZEN:
			var cell := Vector3i(((p as Node3D).global_position / CELL).floor())
			if not grid.has(cell):
				grid[cell] = []
			grid[cell].append([p, Borrow.bounds(p).size.length() * 0.5])
	for cell: Vector3i in grid:
		for ea: Array in grid[cell]:
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						for eb: Array in grid.get(cell + Vector3i(dx, dy, dz), []):
							if ea[0].get_instance_id() < eb[0].get_instance_id():
								_try(ea[0], eb[0], ea[1] + eb[1] + 0.3)


func _try(a: RigidBody3D, b: RigidBody3D, reach: float) -> void:
	if a.global_position.distance_to(b.global_position) > reach or welds.has(_key(a, b)):
		return # too far apart for their boxes to meet, or welded already
	if city.bonds.body_of(a) == city.bonds.body_of(b) or not _may(a, b) or not _may(b, a):
		return
	if city.world.fragments_touch(city.bridge.fragment_of(a), city.bridge.fragment_of(b)):
		welds[_key(a, b)] = [a, b]
		Budget.ask(&"weld", func() -> void:
			if is_instance_valid(a) and is_instance_valid(b) and frost_of(a) >= THAWED and frost_of(b) >= THAWED:
				city.bonds.bond(a, b))


static func _key(a: RigidBody3D, b: RigidBody3D) -> String:
	var x := a.get_instance_id()
	var y := b.get_instance_id()
	return "%d:%d" % [mini(x, y), maxi(x, y)]


## The most frost round a piece's middle: one point can fall between the cells of a thin piece.
func frost_of(p: RigidBody3D) -> float:
	var f: VoxelFragment = city.bridge.fragment_of(p)
	if f == null:
		return 0.0
	var most := 0.0
	for d: Vector3 in [Vector3.ZERO, Vector3.UP * 0.15, Vector3.DOWN * 0.15, Vector3.LEFT * 0.15, Vector3.RIGHT * 0.15]:
		most = maxf(most, f.get_chemistry(p.global_position + d).get("frost", 0.0))
		if most >= FROZEN:
			break
	return most


## The Core's build freezes only to an anchored one.
func _may(a: RigidBody3D, b: RigidBody3D) -> bool:
	if not city.bonds.build_has_meta(a, &"tk_unliftable"):
		return true
	for p: RigidBody3D in city.bonds.get_parts(b):
		if city.bonds.is_anchored(p):
			return true
	return false


