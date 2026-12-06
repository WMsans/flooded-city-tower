class_name Loot
extends Node
## What a seed lays out to find: a crate for every device at least twice, dealt by tier (common devices on islands
## and ruins, the middling ones on ships and walls, the rare ones up on floating islands and the spire),
## fuel drums and hanging slabs. Each thing appears only once its ground is loaded with collision, near a player.

const COMMON: Array[StringName] = [&"fan", &"wheel", &"balloon", &"flame", &"spring", &"steering_stick", &"stabilizer", &"trigger"]
const MIDDLING: Array[StringName] = [&"rocket", &"shock", &"cannon", &"chiller", &"time_bomb"]
const RARE: Array[StringName] = [&"hover_plate", &"rocket", &"cannon", &"chiller", &"shock"]
const NEAR := 40.0 ## metres from a player within which things appear (the viewers' collision distance)
const CRATE := preload("res://game/world/crate.tscn")
const CRATE_HALF := 0.45 ## half the crate's height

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


## The layout for a city: [{what: device name | &"drum" | &"slab", at: Vector3}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["loot", g.seed])
	var out: Array[Dictionary] = []
	var tiers := {&"crate_low": COMMON, &"crate_mid": MIDDLING, &"crate_high": RARE}
	var spots := {}
	for t: StringName in tiers:
		spots[t] = Array(g.get_spawn_points(t))
	# Every device twice first, each on a spot of its own tier when one is left.
	for n: StringName in DeviceTable.NAMES + DeviceTable.NAMES:
		var tier: StringName = &"crate_low" if COMMON.has(n) else (&"crate_high" if n == &"hover_plate" else &"crate_mid")
		var from: Array = spots[tier] if not spots[tier].is_empty() else _fullest(spots)
		if from.is_empty():
			break
		out.append({"what": n, "at": from.pop_at(rng.randi() % from.size())})
	for t: StringName in tiers:
		for at: Vector3 in spots[t]:
			out.append({"what": tiers[t][rng.randi() % tiers[t].size()], "at": at})
	for at in g.get_spawn_points(&"drum"):
		out.append({"what": &"drum", "at": at})
	for at in g.get_spawn_points(&"slab"):
		out.append({"what": &"slab", "at": at})
	return out


static func _fullest(spots: Dictionary) -> Array:
	var best: Array = []
	for t in spots:
		if spots[t].size() > best.size():
			best = spots[t]
	return best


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
		_:
			var crate := CRATE.instantiate() as RigidBody3D
			crate.set_meta(&"contents", e.what)
			city.parts.add_child(crate)
			var ground := city.world.raycast(at, Vector3.DOWN, 3.0) # the spot is a standing height: set it down
			crate.global_position = ground.position + Vector3(0, CRATE_HALF, 0) if not ground.is_empty() else at
			city.bonds.set_anchored(crate, true) # it stays where it was put; the hand's Detach frees it
