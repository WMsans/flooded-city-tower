class_name Loot
extends Node
## What a seed lays out to find: fuel drums and hanging slabs. Each thing appears only once its ground is loaded with
## collision, near a player.

const NEAR := 40.0 ## metres from a player within which things appear (the viewers' collision distance)

@export var city: CityWorld

var plan: Array[Dictionary] = []
var spawned := 0
var _waiting: Array[int] = []
var _clock := 0.0


func _ready() -> void:
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))


func pending() -> int:
	return _waiting.size()


## The layout for a city: [{what: &"drum" | &"slab", at: Vector3}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for at in g.get_spawn_points(&"drum"):
		out.append({"what": &"drum", "at": at})
	for at in g.get_spawn_points(&"slab"):
		out.append({"what": &"slab", "at": at})
	return out


func _process(dt: float) -> void:
	_clock += dt
	if _clock < 0.5 or _waiting.is_empty():
		return
	_clock = 0.0
	var players := get_tree().get_nodes_in_group(&"player")
	for i in _waiting.duplicate():
		var e: Dictionary = plan[i]
		var at: Vector3 = e.at
		if not players.any(func(p: Node3D) -> bool: return p.global_position.distance_to(at) < NEAR):
			continue
		if not city.world.is_area_ready(AABB(at - Vector3(2, 2, 2), Vector3(4, 4, 4)), true):
			continue
		_spawn(e)
		_waiting.erase(i)
		spawned += 1


func _spawn(e: Dictionary) -> void:
	var at: Vector3 = e.at
	match e.what:
		&"drum": # a fuel drum stamped into the city: it is voxels, so it burns and blows up as fuel does
			city.world.build_cylinder(Transform3D(Basis(), at + Vector3(0, -0.15, 0)), 0.45, 0.6, Mat.FUEL, true)
		&"slab": # a concrete slab hanging off the edge it stands on
			city.world.build_box(Transform3D(Basis(), at + Vector3(0, 0.3, 0)), Vector3(1.5, 0.25, 1.0), Mat.CONCRETE, true)
