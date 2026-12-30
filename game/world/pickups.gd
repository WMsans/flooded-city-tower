class_name Pickups
extends Loot
## Where a seed's relic chests lie: one chest per well-spaced spot from CityTerrainGenerator.get_chest_spots(),
## Bloody Burn on the Starter Pier, four guaranteed Intake across the seed, and tier-weighted rolls by spot danger.
## Visible chests spawn lightweight distant static chest proxies out to 110 m; buried chests spawn zero distant
## proxies so they never leak through far LOD terrain. Exposes unopened_within() for the PEAK ChestLocator.

const PICKUP_SCENE := preload("res://game/world/pickup.tscn")
const GUARANTEED := &"intake"
const GUARANTEED_COUNT := 4
const GUARANTEE_CEILING := 45.0 ## m: spots below this can hold a guaranteed Intake
const TIER_ORDER: Array[StringName] = [&"common", &"uncommon", &"rare", &"chaotic"]
const TIER_WEIGHTS := {
	&"crate_low": [72, 20, 5, 3],
	&"crate_mid": [50, 30, 14, 6],
	&"crate_high": [25, 30, 30, 15],
}

var _proxies := {} ## int plan index -> Node3D distant visual proxy (visible chests only)
var _live := {} ## int plan index -> Pickup live spawned chest
var _opened := {} ## int plan index -> true once opened (stops locator pings even if relic left behind)
var _proxy_root: Node3D
var _proxy_clock := 0.0


func _ready() -> void:
	pass # the city lays these out, once its seed is set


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
	_live.clear()
	_opened.clear()
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	for i in plan.size():
		var e: Dictionary = plan[i]
		e["idx"] = i
		plan[i] = e
		if _lock_mode(e) == 1:
			continue
		var relic := Relics.make(e.value)
		var proxy: Node3D = ChestVisual.build(relic, true)
		proxy.position = e.at
		var tilt: Vector2 = e.get("tilt", Vector2.ZERO)
		proxy.rotation = Vector3(tilt.x, float(e.get("yaw", 0.0)), tilt.y)
		_proxy_root.add_child(proxy)
		_proxies[i] = proxy


## Marks chest `idx` as opened so the locator immediately stops tracking it.
func mark_opened(idx: int) -> void:
	if idx >= 0:
		_opened[idx] = true


## All non-opened, non-drowned chests within `max_range` of `from`: [{idx, at, buried, dist}].
func unopened_within(from: Vector3, max_range: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var max_sq := max_range * max_range
	var flood_level := city.flood.level if city != null and city.flood != null else -1e9
	for i in plan.size():
		if _opened.has(i):
			continue
		var e: Dictionary = plan[i]
		var pos: Vector3 = e.at
		var live: Variant = _live.get(i)
		if live is Pickup and is_instance_valid(live) and not (live as Node).is_queued_for_deletion():
			var pk := live as Pickup
			if pk.state != Pickup.State.CLOSED:
				_opened[i] = true
				continue
			pos = pk.global_position
		if flood_level > pos.y + 1.5:
			continue
		var d_sq := from.distance_squared_to(pos)
		if d_sq <= max_sq:
			out.append({
				"idx": i,
				"at": pos,
				"buried": bool(e.get("buried", false)),
				"dist": sqrt(d_sq),
			})
	return out


static func _lock_mode(spot: Dictionary) -> int:
	return int(spot.get("lock_mode", 1 if bool(spot.get("buried", false)) else 0))


## The layout for a city: [{what: &"relic", value: id, at: Vector3, buried: bool, lock_mode: int, yaw: float,
## tilt: Vector2}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = g.seed
	var out: Array[Dictionary] = []
	var spots: Array = g.get_chest_spots()
	var pois := g.get_pois()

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
	for spot_v in spots:
		var spot: Dictionary = spot_v
		var tier_name: StringName = spot.tier
		var lock_mode := _lock_mode(spot)
		if tier_name == &"starter_relic":
			out.append({
				"what": &"relic",
				"value": &"bloody_burn",
				"at": spot.at,
				"buried": false,
				"lock_mode": lock_mode,
				"yaw": float(spot.yaw),
				"tilt": spot.tilt,
			})
			continue
		slots.append({
			"at": spot.at,
			"tier": roll_tier(tier_name, rng),
			"buried": bool(spot.buried),
			"lock_mode": lock_mode,
			"yaw": float(spot.yaw),
			"tilt": spot.tilt,
			"poi_index": int(spot.poi_index),
		})

	var guaranteed: Array[int] = []
	# Prefer a visible spot on the anchor Sunken Island for the player's first guaranteed Intake.
	if anchor_idx >= 0:
		for pass_idx in 2:
			var want_buried := pass_idx == 1
			for i in slots.size():
				if int(slots[i].poi_index) == anchor_idx and bool(slots[i].buried) == want_buried:
					guaranteed.append(i)
					break
			if not guaranteed.is_empty():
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
		out.append({
			"what": &"relic",
			"value": id,
			"at": slots[i].at,
			"buried": bool(slots[i].buried),
			"lock_mode": int(slots[i].lock_mode),
			"yaw": float(slots[i].yaw),
			"tilt": slots[i].tilt,
		})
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
	if entries.is_empty():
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
	var p := PICKUP_SCENE.instantiate() as Pickup
	p.what = e.what
	p.value = e.value
	p.position = e.at
	p.buried = bool(e.get("buried", false))
	p.lock_mode = _lock_mode(e)
	p.plan_idx = idx
	p.chest_yaw = float(e.get("yaw", 0.0))
	p.chest_tilt = e.get("tilt", Vector2.ZERO)
	p.city = city
	_live[idx] = p
	add_child(p)
