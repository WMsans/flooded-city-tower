class_name Pickups
extends Loot
## Where a seed's relics lie: 32 solo on the generator's crate spots (one on a low spot, two on a mid one, three on
## a high one), four guaranteed Intake on spots below 45 m, and tier-weighted rolls by spot danger. Like Loot, each
## appears only once its ground is loaded.

const SOLO_TOTAL := 32 ## relics a seed deals, fewer when it has fewer spots
const GUARANTEED := &"intake"
const GUARANTEED_COUNT := 4
const GUARANTEE_CEILING := 45.0 ## m: spots below this can hold a guaranteed Intake
const PER_SPOT := {&"crate_low": 1, &"crate_mid": 2, &"crate_high": 3}
const TIER_ORDER: Array[StringName] = [&"common", &"uncommon", &"rare", &"chaotic"]
const TIER_WEIGHTS := {
	&"crate_low": [72, 20, 5, 3],
	&"crate_mid": [50, 30, 14, 6],
	&"crate_high": [25, 30, 30, 15],
}


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))


## The layout for a city: [{what: &"relic", value: the relic's id, at: Vector3}]. Solo: one deal for the seed.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = g.seed
	var spots: Array[Dictionary] = [] # [{at, slots, tier}]
	for tier: StringName in PER_SPOT:
		for at: Vector3 in g.get_spawn_points(tier):
			spots.append({"at": at, "slots": PER_SPOT[tier], "tier": tier})
	for i in range(spots.size() - 1, 0, -1): # shuffled by the seed (Array.shuffle uses the global generator)
		var j := rng.randi() % (i + 1)
		var kept := spots[i]
		spots[i] = spots[j]
		spots[j] = kept
	var slots: Array[Dictionary] = []
	for s in spots:
		var at: Vector3 = s.at
		var tier := roll_tier(s.tier, rng)
		for k in int(s.slots):
			var offset := Vector3.ZERO if k == 0 else Vector3.RIGHT.rotated(Vector3.UP, PI * (k - 1))
			slots.append({"at": at + offset, "tier": tier})
	if slots.size() > SOLO_TOTAL:
		var extras := slots.slice(SOLO_TOTAL)
		slots.resize(SOLO_TOTAL)
		var low := slots.filter(func(s: Dictionary) -> bool: return (s.at as Vector3).y < GUARANTEE_CEILING).size()
		for e in extras:
			if low >= 2:
				break
			if (e.at as Vector3).y >= GUARANTEE_CEILING:
				continue
			for i in range(slots.size() - 1, -1, -1):
				if (slots[i].at as Vector3).y >= GUARANTEE_CEILING:
					slots[i] = e
					low += 1
					break
	var guaranteed := {}
	for i in slots.size():
		if guaranteed.size() >= GUARANTEED_COUNT:
			break
		if (slots[i].at as Vector3).y < GUARANTEE_CEILING:
			guaranteed[i] = true
	if guaranteed.size() < GUARANTEED_COUNT:
		for i in slots.size():
			if guaranteed.size() >= GUARANTEED_COUNT:
				break
			if not guaranteed.has(i):
				guaranteed[i] = true
	var by_tier := _pools()
	var out: Array[Dictionary] = []
	for i in slots.size():
		var id := GUARANTEED if guaranteed.has(i) else _roll_relic(by_tier, slots[i].tier, rng)
		out.append({"what": &"relic", "value": id, "at": slots[i].at})
	return out


## The tier a spot rolls, before a relic within that tier is picked.
static func roll_tier(spot: StringName, rng: RandomNumberGenerator) -> StringName:
	var weights: Array = TIER_WEIGHTS.get(spot, TIER_WEIGHTS[&"crate_low"])
	var total := 0.0
	for w in weights:
		total += float(w)
	var at := rng.randf() * total
	for i in weights.size():
		at -= float(weights[i])
		if at < 0.0:
			return TIER_ORDER[i]
	return TIER_ORDER[-1]


static func _pools() -> Dictionary:
	var by_tier := {}
	for id in Relics.ids():
		var r := Relics.make(id)
		var w := r.weight()
		if w <= 0.0:
			continue
		var tier := r.tier()
		if not by_tier.has(tier):
			by_tier[tier] = []
		(by_tier[tier] as Array).append({"id": id, "weight": w})
	return by_tier


static func _roll_relic(by_tier: Dictionary, tier: StringName, rng: RandomNumberGenerator) -> StringName:
	var entries: Array = by_tier.get(tier, [])
	if entries.is_empty(): # ponytail: shortcut: empty tier falls back to all tiers until Tasks 29-32 fill the catalog
		entries = []
		for t in by_tier:
			entries.append_array(by_tier[t])
	if entries.is_empty():
		return &""
	var total := 0.0
	for e: Dictionary in entries:
		total += float(e.weight)
	var at := rng.randf() * total
	for e: Dictionary in entries:
		at -= float(e.weight)
		if at < 0.0:
			return e.id
	return entries[-1].id


func _spawn(e: Dictionary) -> void:
	var p := Pickup.new()
	p.what = e.what
	p.value = e.value
	p.position = e.at
	add_child(p)
