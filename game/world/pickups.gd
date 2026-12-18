class_name Pickups
extends Loot
## Where a seed's relics lie: about 30, on the generator's crate spots, more on the riskier places (one on a low spot,
## two on a mid one, three on a high one), and at least four Intake relics so that hardness 5 can be reached. Like Loot,
## each appears only once its ground is loaded.

const TARGET := 30 ## relics a seed deals, fewer when it has fewer spots
const GUARANTEED := &"intake"
const GUARANTEED_COUNT := 4
const PER_SPOT := {&"crate_low": 1, &"crate_mid": 2, &"crate_high": 3}


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))


## The layout for a city: [{what: &"relic", value: the relic's id, at: Vector3}]. Solo: one deal for the seed.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = g.seed
	var spots: Array[Dictionary] = [] # [{at, slots}]
	for tier: StringName in PER_SPOT:
		for at: Vector3 in g.get_spawn_points(tier):
			spots.append({"at": at, "slots": PER_SPOT[tier]})
	for i in range(spots.size() - 1, 0, -1): # shuffled by the seed (Array.shuffle uses the global generator)
		var j := rng.randi() % (i + 1)
		var kept := spots[i]
		spots[i] = spots[j]
		spots[j] = kept
	var pool: Array[StringName] = []
	var total := 0.0
	for id in Relics.ids():
		var w := Relics.make(id).weight()
		if w > 0.0:
			pool.append(id)
			total += w
	var out: Array[Dictionary] = []
	for i in spots.size():
		var at: Vector3 = spots[i].at
		for k in int(spots[i].slots):
			if out.size() >= TARGET:
				return out
			var offset := Vector3.ZERO if k == 0 else Vector3.RIGHT.rotated(Vector3.UP, PI * (k - 1))
			var id := GUARANTEED if i < GUARANTEED_COUNT and k == 0 else _weighted(pool, total, rng)
			out.append({"what": &"relic", "value": id, "at": at + offset})
	return out


static func _weighted(pool: Array[StringName], total: float, rng: RandomNumberGenerator) -> StringName:
	var at := rng.randf() * total
	for id in pool:
		at -= Relics.make(id).weight()
		if at < 0.0:
			return id
	return pool[-1]


func _spawn(e: Dictionary) -> void:
	var p := Pickup.new()
	p.what = e.what
	p.value = e.value
	p.position = e.at
	add_child(p)
