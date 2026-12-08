class_name Swarm
extends Node
## The night's climbers: 200 out of the flood round a player in three swells, at most 60 alive at once and 90 in any
## minute. Their times are the seed's. At dawn the survivors go back to the water.

const TOTAL := 160
const SPREAD := 0.1 ## of the night: how wide a swell is
const OUT := Vector2(30.0, 45.0) ## metres from the player they come up at

@export var city: CityWorld
@export var night := 180.0
@export var alive_cap := 40

var spawned := 0
var _plan: Array[float] = []
var _t := 0.0
var _running := false
var _rng := RandomNumberGenerator.new()


## Spawn times for a night of `length` seconds: three swells at its first, middle and last sixth.
static func schedule(length: float, run_seed: int) -> Array[float]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["swarm", run_seed])
	var out: Array[float] = []
	for i in TOTAL:
		var swell := i % 3
		var t := rng.randfn(length * (1.0 + 2.0 * swell) / 6.0, length * SPREAD)
		out.append(clampf(t, 0.0, length))
	out.sort()
	return out


func alive() -> int:
	return get_tree().get_nodes_in_group(&"mutant").filter(func(m: Node) -> bool:
		return (m as Climber).mode != Climber.DEAD).size()


func begin() -> void:
	_plan = schedule(night, city.run_seed)
	_rng.seed = hash(["swarm places", city.run_seed])
	_t = 0.0
	spawned = 0
	_running = true


func retreat() -> void:
	_running = false
	for m in get_tree().get_nodes_in_group(&"mutant"):
		(m as Climber).retreat()


func _physics_process(dt: float) -> void:
	if not _running:
		return
	_t += dt
	while spawned < _plan.size() and _plan[spawned] <= _t and alive() < alive_cap:
		_spawn()


func _spawn() -> void:
	var players := get_tree().get_nodes_in_group(&"player")
	var centre: Vector3 = (players[0] as Node3D).global_position if not players.is_empty() else Vector3.ZERO
	var at := centre
	for attempt in 8: # open water, not inside a ruin
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(OUT.x, OUT.y)
		at = Vector3(centre.x + cos(a) * r, city.flood.level - 0.5, centre.z + sin(a) * r)
		if not city.generator.is_solid(at) and not city.generator.is_solid(at + Vector3.UP):
			break
	var k: Climber = preload("res://game/mutants/climber.tscn").instantiate()
	k.city = city
	city.add_child(k)
	k.global_position = at
	spawned += 1
