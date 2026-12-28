class_name Pickups
extends Loot
## Where a seed's relics lie: guaranteed per-POI quotas on the generator's crate spots (apex spot first), Bloody
## Burn on the Starter Pier, four guaranteed Intake across the seed, and tier-weighted rolls by spot danger. Like
## Loot, each appears only once its ground is loaded; distant proxies carry the artifact look out to 160 m.

const GUARANTEED := &"intake"
const GUARANTEED_COUNT := 4
const GUARANTEE_CEILING := 45.0 ## m: spots below this can hold a guaranteed Intake
const POI_QUOTAS := {&"island": 2, &"ruin_cluster": 2, &"ship": 3, &"wall": 3, &"floating_island": 3, &"spire": 4}
const PER_SPOT := {&"crate_low": 1, &"crate_mid": 2, &"crate_high": 3}
const SPOT_OFFSET := 0.9 ## m horizontal ring for multi-relic spots
const TIER_ORDER: Array[StringName] = [&"common", &"uncommon", &"rare", &"chaotic"]
const TIER_WEIGHTS := {
	&"crate_low": [72, 20, 5, 3],
	&"crate_mid": [50, 30, 14, 6],
	&"crate_high": [25, 30, 30, 15],
}

var _proxies := {} ## int plan index -> Node3D distant visual proxy
var _proxy_root: Node3D
var _proxy_clock := 0.0


func _ready() -> void:
	_ensure_proxy_root() # the city lays these out, once its seed is set


func _ensure_proxy_root() -> void:
	if _proxy_root == null or not is_instance_valid(_proxy_root):
		_proxy_root = Node3D.new()
		_proxy_root.name = &"Proxies"
		add_child(_proxy_root)


func lay() -> void:
	_ensure_proxy_root()
	for child in _proxy_root.get_children():
		child.free()
	_proxies.clear()
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	for i in plan.size():
		var e: Dictionary = plan[i]
		e["idx"] = i
		plan[i] = e
		var relic := Relics.make(e.value)
		var color: Color = relic.color() if relic != null else Color.WHITE
		var proxy := Pickup.make_visual(color)
		proxy.position = e.at
		_proxy_root.add_child(proxy)
		_proxies[i] = proxy


## The layout for a city: [{what: &"relic", value: the relic's id, at: Vector3}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = g.seed
	var out: Array[Dictionary] = []
	var starter := g.get_spawn_points(&"starter_relic")
	if not starter.is_empty():
		out.append({"what": &"relic", "value": &"bloody_burn", "at": starter[0]})
	var pois := g.get_pois()
	var spots_by_poi := {}
	for tier: StringName in PER_SPOT:
		for at: Vector3 in g.get_spawn_points(tier):
			var owner := -1
			var best := 1e9
			for i in pois.size():
				var poi: Dictionary = pois[i]
				if not (poi.aabb as AABB).grow(2.5).has_point(at):
					continue
				var ctr: Vector3 = poi.center
				var dist := at.distance_squared_to(ctr)
				if dist < best:
					best = dist
					owner = i
			if owner < 0:
				continue
			if not spots_by_poi.has(owner):
				spots_by_poi[owner] = []
			(spots_by_poi[owner] as Array).append({"at": at, "tier": tier})
	var anchor_idx := -1
	var anchor_dist := 1e9
	for i in pois.size():
		var poi: Dictionary = pois[i]
		if poi.kind != &"island":
			continue
		var ctr: Vector3 = poi.center
		var d := Vector2(ctr.x, ctr.z).length()
		if d < anchor_dist:
			anchor_dist = d
			anchor_idx = i
	var slots: Array[Dictionary] = []
	for i in pois.size():
		var poi: Dictionary = pois[i]
		var remaining := int(POI_QUOTAS.get(poi.kind, 0))
		if remaining <= 0 or not spots_by_poi.has(i):
			continue
		for spot: Dictionary in (spots_by_poi[i] as Array):
			if remaining <= 0:
				break
			var tier_name: StringName = spot.tier
			var tier := roll_tier(tier_name, rng)
			var take_n := mini(int(PER_SPOT.get(tier_name, 1)), remaining)
			var base: Vector3 = spot.at
			for k in take_n:
				var offset := Vector3.ZERO
				if take_n > 1:
					offset = Vector3.RIGHT.rotated(Vector3.UP, TAU * float(k) / float(take_n)) * SPOT_OFFSET
				slots.append({"at": base + offset, "tier": tier, "poi_index": i})
			remaining -= take_n
	var guaranteed: Array[int] = []
	if anchor_idx >= 0:
		for i in slots.size():
			if int(slots[i].poi_index) == anchor_idx:
				guaranteed.append(i)
				break
	var below_needed := 2
	if not guaranteed.is_empty() and (slots[guaranteed[0]].at as Vector3).y < GUARANTEE_CEILING:
		below_needed = 1
	for i in slots.size():
		if below_needed <= 0 or guaranteed.size() >= GUARANTEED_COUNT:
			break
		if guaranteed.has(i) or (slots[i].at as Vector3).y >= GUARANTEE_CEILING:
			continue
		guaranteed.append(i)
		below_needed -= 1
	for i in slots.size():
		if guaranteed.size() >= GUARANTEED_COUNT:
			break
		if not guaranteed.has(i):
			guaranteed.append(i)
	var by_tier := _pools()
	for i in slots.size():
		var id: StringName = GUARANTEED if guaranteed.has(i) else _roll_relic(by_tier, slots[i].tier, rng)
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
	if entries.is_empty(): # defensive: all four shipped tiers have weighted relics, so this only guards an empty pool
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


func _process(dt: float) -> void:
	super._process(dt)
	_proxy_clock += dt
	if _proxy_clock < 0.5:
		return
	_proxy_clock = 0.0
	if city == null:
		return
	for key in _proxies.keys():
		var idx := int(key)
		var proxy: Variant = _proxies.get(idx)
		if not (proxy is Node3D) or not is_instance_valid(proxy):
			_proxies.erase(idx)
			continue
		var at: Vector3 = (proxy as Node3D).position
		if city.flood.level > at.y + 2.0:
			(proxy as Node3D).free()
			_proxies.erase(idx)
			_waiting.erase(idx)


func _spawn(e: Dictionary) -> void:
	var idx := int(e.get("idx", -1))
	if _proxies.has(idx):
		var proxy: Variant = _proxies[idx]
		if proxy is Node3D and is_instance_valid(proxy):
			(proxy as Node3D).free()
		_proxies.erase(idx)
	var p := Pickup.new()
	p.what = e.what
	p.value = e.value
	p.position = e.at
	add_child(p)
