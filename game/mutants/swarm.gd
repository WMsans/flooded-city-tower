class_name Swarm
extends Node
## The night's mutants: TOTALS of them, by night, in three swells, at most alive_cap alive at once, each out of the
## water nearest a living player (beneath them, on a raft), or, for one high on a perch, climbers on its walls below
## them. All climbers the first night; from the second a tenth are chewers and a tenth swimmers. Their times and order
## are the seed's. At dawn the survivors go back to the water.

const TOTALS: Array[int] = [40, 70, 100, 130, 160]
const SHARE := 0.1 ## of a night from the second: chewers, and again swimmers
const SPREAD := 0.1 ## of the night: how wide a swell is
const UNDER := 3.0 ## metres round a player off the ground that they come up within
const REACH := 400.0 ## metres a ground-standing player's water is looked for along each way
const PERCH := 40.0 ## metres over the water past which climbers come up the perch's own walls, below the player
const PERCH_BELOW := Vector2(25.0, 35.0) ## metres under the player they come up there: inside the player's collision

@export var city: CityWorld
@export var night := 150.0 ## seconds
@export var alive_cap := 40

var spawned := 0
var _plan: Array[float] = []
var _roster: Array[StringName] = [] ## who each of them is, in the order they come
var _t := 0.0
var _running := false
var _rng := RandomNumberGenerator.new()


## Spawn times for `total` in a night of `length` seconds: three swells at its first, middle and last sixth.
static func schedule(length: float, run_seed: int, total: int) -> Array[float]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["swarm", run_seed])
	var out: Array[float] = []
	for i in total:
		var swell := i % 3
		var t := rng.randfn(length * (1.0 + 2.0 * swell) / 6.0, length * SPREAD)
		out.append(clampf(t, 0.0, length))
	out.sort()
	return out


## Who comes on night `n`, in the order they come.
static func roster(run_seed: int, n: int) -> Array[StringName]:
	var total := TOTALS[clampi(n, 1, TOTALS.size()) - 1]
	var out: Array[StringName] = []
	out.resize(total)
	out.fill(&"climber")
	if n < 2:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["swarm roles", run_seed, n])
	var free := range(total)
	var share := roundi(total * SHARE)
	for i in share * 2:
		out[free.pop_at(rng.randi() % free.size())] = &"chewer" if i < share else &"swimmer"
	return out


func alive() -> int:
	return get_tree().get_nodes_in_group(&"mutant").filter(func(m: Node) -> bool:
		return (m as Mutant).mode != Mutant.DEAD).size()


## The night `n` begins.
func begin(n: int = 1) -> void:
	_plan = schedule(night, city.run_seed, TOTALS[clampi(n, 1, TOTALS.size()) - 1])
	_roster = roster(city.run_seed, n)
	_rng.seed = hash(["swarm places", city.run_seed])
	_t = 0.0
	spawned = 0
	_running = true


func retreat() -> void:
	_running = false
	for m in get_tree().get_nodes_in_group(&"mutant"):
		(m as Mutant).retreat()


func _physics_process(dt: float) -> void:
	if not _running:
		return
	_t += dt
	while spawned < _plan.size() and _plan[spawned] <= _t and alive() < alive_cap:
		if not _spawn():
			break


## One more, if there is a living player to come for.
func _spawn() -> bool:
	var living := get_tree().get_nodes_in_group(&"player").filter(func(p: Player) -> bool: return p.state != Player.DEAD)
	if living.is_empty():
		return false # it waits
	var kind := _roster[spawned]
	var k: Mutant = (preload("res://game/mutants/swimmer.tscn") if kind == &"swimmer" else preload("res://game/mutants/climber.tscn")).instantiate()
	if kind == &"chewer":
		(k as Climber).role = kind
	k.city = city
	city.add_child(k)
	var p: Player = living[_rng.randi() % living.size()]
	var wall := _on_walls(p) if k is Climber else {}
	if wall.is_empty():
		k.global_position = rise_point(p)
	else: # it comes up clinging to the perch
		k.global_position = wall.position
		(k as Climber).normal = wall.normal
		k.mode = Mutant.CRAWL
	spawned += 1
	return true


## For a player more than PERCH over the water: a place on a wall within 40 m of them, PERCH_BELOW under them, where a
## climber clings, as {position, normal}; empty when they are lower or none is found.
func _on_walls(p: Player) -> Dictionary:
	var at := p.global_position
	if at.y - city.flood.level <= PERCH:
		return {}
	for i in 12:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var from := Vector3(at.x, at.y - _rng.randf_range(PERCH_BELOW.x, PERCH_BELOW.y), at.z) + way * 40.0
		var hit := city.world.raycast(from, -way, 40.0) # in from 40 m out: the first face toward them
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.5 or from.distance_to(hit.position) < 1.0:
			continue # none, a ledge, or it began inside something
		var q: Vector3 = hit.position + hit.normal * Climber.STAND
		if city.world.get_density(q) < 0.5 and city.world.get_density(q + Vector3.UP * 0.5) < 0.5:
			return {"position": q, "normal": hit.normal}
	return {}


## Where a mutant comes up for `p`: beneath them when nothing of the city is under them (a raft, a part, the water);
## else in the open water nearest them, along one of eight ways.
func rise_point(p: Player) -> Vector3:
	var level := city.flood.level
	var at := p.global_position
	if city.world.raycast(at, Vector3.DOWN, maxf(at.y - level, 0.0) + 0.5).is_empty():
		for i in 8: # beneath them, if the water there is open (not a wall they are against, not the seabed)
			var a := _rng.randf() * TAU
			var r := _rng.randf() * UNDER
			var q := Vector3(at.x + cos(a) * r, level - 1.5, at.z + sin(a) * r)
			if _open(q):
				return q
	var found: Array[Vector3] = []
	for i in 8:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var d := 0.0
		while d <= REACH:
			var q := Vector3(at.x, level, at.z) + way * d
			if _open(q + Vector3.DOWN * 0.5):
				found.append(q + Vector3.DOWN * 0.5)
				break
			d += 2.0
	return found[_rng.randi() % found.size()] if not found.is_empty() else Vector3(at.x, level - 0.5, at.z)


## Room for a mutant at `q`: nothing of the city, as generated or as built, within half a metre up or down or a
## metre round.
func _open(q: Vector3) -> bool:
	for o: Vector3 in [Vector3.ZERO, Vector3.UP * 0.5, Vector3.DOWN * 0.5, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if city.generator.is_solid(q + o) or city.world.get_density(q + o) > 0.0:
			return false
	return true
