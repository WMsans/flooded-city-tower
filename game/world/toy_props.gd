class_name ToyProps
extends Loot
## Deterministically scatters the five low-poly physics toy props across safe flat surfaces on non-skyline POIs,
## maintaining lightweight distant proxies out to 85 m until players enter Loot.NEAR (40 m).

const SCENES := {
	&"brazier": preload("res://game/world/toys/blazing_brazier.tscn"),
	&"fuel_drum": preload("res://game/world/toys/fuel_drum_toy.tscn"),
	&"rubber_pad": preload("res://game/world/toys/rubber_bumper_toy.tscn"),
	&"cryo_tank": preload("res://game/world/toys/cryo_tank_toy.tscn"),
	&"spark_box": preload("res://game/world/toys/spark_box_toy.tscn"),
}
const SCRIPTS := {
	&"wind_fan": preload("res://game/world/toys/wind_fan_toy.gd"),
	&"pressure_tank": preload("res://game/world/toys/pressure_tank_toy.gd"),
	&"heavy_steel_cap": preload("res://game/world/toys/heavy_steel_cap_toy.gd"),
}
const TILE_RADIUS := 4 ## 4 * 30 m = 120 m rolling entry window for SKYLINE & Open-Ocean toys
const EVICT_DIST := 165.0 ## m horizontal eviction hysteresis
const RELOCATED_DIST := 25.0 ## m from spawn anchor before a live toy survives tile eviction
const PROXY_RANGE := 85.0
const PROXY_MARGIN := 15.0
const MIN_SPACING := 4.0 ## m horizontal between any two toys
const CHEST_SPACING := 2.5 ## m 3D between any toy and any chest spot
const REACTIVE_SAFE_DIST := 10.0 ## m 3D separating fuel_drum/pressure_tank from brazier, spark_box, or hot/charged Landmarks
const HAZARD_SAFE_DIST := 6.0 ## m 3D cross-system anti-self-detonation distance vs WorldHazards
const TIMBER_CHEST_SPACING := 5.0 ## m horizontal separating brazier from chests sitting on Mat.TIMBER
const INNER_PROBE_RADIUS := 0.75 ## m inner horizontal probe ring for reactive footing-material checks
const MATERIAL_PROBE_RADIUS := 1.5 ## m horizontal ring radius for reactive footing-material checks
const FLAT_RADIUS := 0.55 ## m cardinal neighbor radius for footing flatness check
const FLAT_MAX_DELTA := 0.28 ## m max neighbor height difference from center footing on non-ship POIs
const SHIP_FLAT_MAX_DELTA := 0.40 ## m max neighbor height difference on listed ship decks
const DRY_MIN_Y := 1.2 ## m min elevation (dry above Dawn 1 flood)
const SCAN_ATTEMPTS := 48
const INWARD_MARGIN := 1.5 ## m shrunk inward from POI AABB horizontally when scanning candidates
const SURFACE_STEP := 0.25
const HEADROOM_LOW := 0.7
const HEADROOM_HIGH := 1.4

const ANCHOR_TRIO: Array[StringName] = [&"brazier", &"rubber_pad", &"fuel_drum"]
const SAFE_FALLBACKS: Array[StringName] = [&"rubber_pad", &"cryo_tank"]
const HAZARD_LANDMARKS: Array[StringName] = [&"boiler", &"embers", &"mast"]

const SPARK_FORBIDDEN: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL]
const BRAZIER_FORBIDDEN: Array[int] = [Mat.TIMBER, Mat.ICE, Mat.SNOW, Mat.CHAR, Mat.FUEL]
const FUEL_FORBIDDEN: Array[int] = [Mat.CHAR, Mat.FUEL]

const POOLS := {
	&"island": [
		{"kind": &"brazier", "w": 30},
		{"kind": &"fuel_drum", "w": 30},
		{"kind": &"rubber_pad", "w": 25},
		{"kind": &"cryo_tank", "w": 8},
		{"kind": &"spark_box", "w": 7},
	],
	&"ship": [
		{"kind": &"fuel_drum", "w": 32},
		{"kind": &"rubber_pad", "w": 24},
		{"kind": &"spark_box", "w": 16},
		{"kind": &"cryo_tank", "w": 8},
		{"kind": &"wind_fan", "w": 10},
		{"kind": &"pressure_tank", "w": 10},
	],
	&"ruin_cluster": [
		{"kind": &"fuel_drum", "w": 20},
		{"kind": &"rubber_pad", "w": 20},
		{"kind": &"spark_box", "w": 16},
		{"kind": &"brazier", "w": 12},
		{"kind": &"cryo_tank", "w": 12},
		{"kind": &"wind_fan", "w": 10},
		{"kind": &"pressure_tank", "w": 10},
	],
	&"wall": [
		{"kind": &"cryo_tank", "w": 24},
		{"kind": &"brazier", "w": 20},
		{"kind": &"fuel_drum", "w": 20},
		{"kind": &"rubber_pad", "w": 16},
		{"kind": &"wind_fan", "w": 10},
		{"kind": &"pressure_tank", "w": 10},
	],
	&"floating_island": [
		{"kind": &"rubber_pad", "w": 28},
		{"kind": &"spark_box", "w": 20},
		{"kind": &"fuel_drum", "w": 16},
		{"kind": &"cryo_tank", "w": 16},
		{"kind": &"wind_fan", "w": 10},
		{"kind": &"pressure_tank", "w": 10},
	],
	&"spire": [
		{"kind": &"rubber_pad", "w": 30},
		{"kind": &"cryo_tank", "w": 24},
		{"kind": &"spark_box", "w": 16},
		{"kind": &"fuel_drum", "w": 8},
		{"kind": &"wind_fan", "w": 12},
		{"kind": &"pressure_tank", "w": 10},
	],
}

const TILE_OPEN_POOL := [
	{"kind": &"brazier", "w": 14},
	{"kind": &"fuel_drum", "w": 16},
	{"kind": &"rubber_pad", "w": 18},
	{"kind": &"cryo_tank", "w": 12},
	{"kind": &"spark_box", "w": 10},
	{"kind": &"wind_fan", "w": 12},
	{"kind": &"pressure_tank", "w": 10},
	{"kind": &"heavy_steel_cap", "w": 8},
]

const TILE_ENCASED_POOL := [
	{"kind": &"fuel_drum", "w": 22},
	{"kind": &"rubber_pad", "w": 20},
	{"kind": &"cryo_tank", "w": 18},
	{"kind": &"spark_box", "w": 14},
	{"kind": &"wind_fan", "w": 14},
	{"kind": &"pressure_tank", "w": 12},
]

var _proxies := {} ## int plan index -> ToyProp distant proxy
var _depleted_ids := {} ## StringName site_id -> true (persists across tile eviction/re-entry)
var _tile_queue: Array[Vector2i] = [] ## far tiles still to enter, nearest first
var _loaded_tiles := {} ## Vector2i -> Array[StringName] toy site_ids loaded for that tile
var _tile_entries := {} ## StringName site_id -> Dictionary toy entry
var _poi_toy_entries := {} ## StringName site_id -> Dictionary named-POI toy site entry
var _detached_toys: Array[ToyProp] = [] ## live toys preserved when their spawn tile evicted
var _proxy_root: Node3D
var _proxy_clock := 0.0


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	_ensure_proxy_root()
	for child in _proxy_root.get_children():
		child.free()
	for child in get_children():
		if child != _proxy_root:
			child.free()
	_proxies.clear()
	_depleted_ids.clear()
	_loaded_tiles.clear()
	_tile_queue.clear()
	_tile_entries.clear()
	_poi_toy_entries.clear()
	_detached_toys.clear()
	spawned = 0
	var raw_plan := deal(city.generator)
	var pois: Array = city.generator.get_pois() if city.generator != null else []
	var anchor_idx := _find_anchor_island(pois)
	var has_anchor := anchor_idx >= 0
	var anchor_box: AABB = (pois[anchor_idx] as Dictionary).aabb if has_anchor else AABB()
	var wh: WorldHazards = city.world_hazards if city != null else null

	# Preserve Anchor Island's ANCHOR_TRIO by neutralizing any conflicting POI hazards first.
	if has_anchor and wh != null:
		for e: Dictionary in raw_plan:
			var kind: StringName = e.kind
			var at: Vector3 = e.at
			if anchor_box.has_point(at) and ANCHOR_TRIO.has(kind):
				if not wh.is_position_reactive_safe(kind, at, HAZARD_SAFE_DIST):
					wh.resolve_poi_conflict(kind, at, HAZARD_SAFE_DIST)

	plan = []
	for raw_i in raw_plan.size():
		var e: Dictionary = raw_plan[raw_i]
		var kind: StringName = e.kind
		var at: Vector3 = e.at
		var is_anchor := has_anchor and anchor_box.has_point(at) and ANCHOR_TRIO.has(kind)
		if not is_anchor and wh != null and not wh.is_position_reactive_safe(kind, at, HAZARD_SAFE_DIST):
			var fb := _pick_non_reactive_fallback(city.generator, wh, at, raw_i)
			if fb == &"":
				continue
			e = e.duplicate()
			e["kind"] = fb
			kind = fb
		var idx := plan.size()
		e["idx"] = idx
		plan.append(e)
		var proxy := _instantiate_kind(kind)
		if proxy == null:
			continue
		proxy.position = at
		proxy.setup(city, e.get("approach", Vector3.FORWARD), true)
		_proxy_root.add_child(proxy)
		_set_visibility_range(proxy)
		_proxies[idx] = proxy
	_load_poi_toy_sites()
	_waiting.assign(range(plan.size()))


func _load_poi_toy_sites() -> void:
	if city == null or city.generator == null:
		return
	var poi_sites: Dictionary = city.generator.get_poi_sites()
	var poi_toys: Array = poi_sites.get("toys", [])
	if poi_toys.is_empty():
		return
	var placed: Array[Dictionary] = []
	for p_entry: Dictionary in plan:
		placed.append(p_entry)
	var flood_level := city.flood.level if city.flood != null else -1e9
	for t_v in poi_toys:
		var t: Dictionary = t_v
		var sid: StringName = t.get("id", &"")
		if sid == &"" or _depleted_ids.has(sid):
			continue
		var at: Vector3 = t.get("at", Vector3.ZERO)
		var slot: StringName = t.get("slot", &"open")
		var approach: Vector3 = t.get("approach", Vector3.FORWARD)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(hash([city.generator.seed, sid]))
		var pool: Array = TILE_ENCASED_POOL if slot == &"encased" else TILE_OPEN_POOL
		var kind := _pick_poi_toy_kind(pool, at, rng, placed)
		if kind == &"":
			continue
		var entry := {
			"id": sid,
			"kind": kind,
			"at": at,
			"approach": approach,
			"slot": slot,
			"proxy": null,
			"live": null,
		}
		_poi_toy_entries[sid] = entry
		placed.append(entry)
		if slot == &"encased" or flood_level <= at.y + 1.5:
			_ensure_proxy_root()
			var proxy := _instantiate_kind(kind)
			if proxy != null:
				proxy.position = at
				proxy.setup(city, approach, true)
				_proxy_root.add_child(proxy)
				_set_visibility_range(proxy)
				entry["proxy"] = proxy


func _pick_poi_toy_kind(pool: Array, at: Vector3, rng: RandomNumberGenerator, placed: Array[Dictionary]) -> StringName:
	var first := _roll_kind(pool, rng)
	if _is_poi_toy_safe(first, at, placed):
		return first
	for item_v in pool:
		var candidate: StringName = (item_v as Dictionary).kind
		if candidate != first and _is_poi_toy_safe(candidate, at, placed):
			return candidate
	return &""


func _is_poi_toy_safe(kind: StringName, at: Vector3, placed: Array[Dictionary]) -> bool:
	if city != null and city.world_hazards != null \
			and not city.world_hazards.is_position_reactive_safe(kind, at, HAZARD_SAFE_DIST):
		return false
	for other: Dictionary in placed:
		if WorldHazards.is_reactive_pair(kind, other.kind) and at.distance_to(other.at) < HAZARD_SAFE_DIST:
			return false
	return true


## True when placing `kind` at `pos` stays at least `min_dist` m from incompatible active/queued toys.
func is_position_reactive_safe(kind: StringName, pos: Vector3, min_dist := HAZARD_SAFE_DIST) -> bool:
	if not WorldHazards.is_igniter(kind) and not WorldHazards.is_explosive(kind) and not WorldHazards.is_flammable(kind):
		return true
	var min_sq := min_dist * min_dist
	for e: Dictionary in plan:
		if WorldHazards.is_reactive_pair(kind, e.kind) and pos.distance_squared_to(e.at) < min_sq:
			return false
	for sid_v in _poi_toy_entries:
		if _depleted_ids.has(sid_v):
			continue
		var e: Dictionary = _poi_toy_entries[sid_v]
		if WorldHazards.is_reactive_pair(kind, e.kind) and pos.distance_squared_to(e.at) < min_sq:
			return false
	for sid_v in _tile_entries:
		if _depleted_ids.has(sid_v):
			continue
		var e: Dictionary = _tile_entries[sid_v]
		if WorldHazards.is_reactive_pair(kind, e.kind) and pos.distance_squared_to(e.at) < min_sq:
			return false
	return true


static func _pick_non_reactive_fallback(g: CityTerrainGenerator, wh: WorldHazards, at: Vector3, seed_offset: int) -> StringName:
	for offset in SAFE_FALLBACKS.size():
		var fb: StringName = SAFE_FALLBACKS[(seed_offset + offset) % SAFE_FALLBACKS.size()]
		if is_footing_safe_for(g, fb, at) and wh.is_position_reactive_safe(fb, at, HAZARD_SAFE_DIST):
			return fb
	return &""


static func _instantiate_kind(kind: StringName) -> ToyProp:
	if SCENES.has(kind):
		return (SCENES[kind] as PackedScene).instantiate() as ToyProp
	if SCRIPTS.has(kind):
		return (SCRIPTS[kind] as GDScript).new() as ToyProp
	return null


static func _is_explosive_kind(kind: StringName) -> bool:
	return kind == &"fuel_drum" or kind == &"pressure_tank"


static func _is_igniter_kind(kind: StringName) -> bool:
	return kind == &"brazier" or kind == &"spark_box"


func _ensure_proxy_root() -> void:
	if _proxy_root == null or not is_instance_valid(_proxy_root):
		_proxy_root = Node3D.new()
		_proxy_root.name = &"Proxies"
		add_child(_proxy_root)


func _set_visibility_range(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			gi.visibility_range_end = PROXY_RANGE
			gi.visibility_range_end_margin = PROXY_MARGIN
		for c in n.get_children():
			stack.append(c)


## The organic scatter layout for a city: [{kind: StringName, at: Vector3, approach: Vector3}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pois: Array = g.get_pois()
	if pois.is_empty():
		return out

	var all_landmarks: Array[Vector3] = []
	var hazard_landmarks: Array[Vector3] = []
	for lm: Dictionary in Landmarks.deal(g):
		var lm_at: Vector3 = lm.at
		all_landmarks.append(lm_at)
		var lm_kind: StringName = lm.get("kind", &"")
		if HAZARD_LANDMARKS.has(lm_kind):
			hazard_landmarks.append(lm_at)

	var chests: Array[Vector3] = []
	var timber_chests: Array[Vector3] = []
	for spot_v in g.get_chest_spots():
		var spot: Dictionary = spot_v
		var at: Vector3 = spot.get("at", Vector3.ZERO)
		chests.append(at)
		if g.get_material(at + Vector3.DOWN * 0.35, 0.5) == Mat.TIMBER:
			timber_chests.append(at)

	var anchor_idx := _find_anchor_island(pois)
	for poi_idx in pois.size():
		var poi: Dictionary = pois[poi_idx]
		var pk: StringName = poi.get("kind", &"")
		if not POOLS.has(pk):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = int(hash([g.seed, poi_idx]))
		if poi_idx == anchor_idx:
			_place_anchor_island(out, g, poi, rng, chests, all_landmarks, hazard_landmarks, timber_chests)
		else:
			_place_poi_scatter(out, g, poi, pk, rng, chests, all_landmarks, hazard_landmarks, timber_chests)
	return out


## Returns true if the terrain material around `p` is safe for spawning `kind`:
## brazier/spark_box check solid walls at bowl/terminal height (no downward leak), while fuel_drum checks footing + ring.
static func is_footing_safe_for(g: CityTerrainGenerator, kind: StringName, p: Vector3) -> bool:
	match kind:
		&"spark_box":
			return _is_upper_walls_clear(g, p, SPARK_FORBIDDEN)
		&"brazier":
			return _is_upper_walls_clear(g, p, BRAZIER_FORBIDDEN)
		&"fuel_drum", &"pressure_tank":
			return _is_footing_ring_clear(g, p, FUEL_FORBIDDEN)
		_:
			return true


static func _is_upper_walls_clear(g: CityTerrainGenerator, p: Vector3, forbidden: Array[int]) -> bool:
	for h: float in [0.45, 1.05]:
		var center_probe := Vector3(p.x, p.y + h, p.z)
		if forbidden.has(g.get_material(center_probe, 0.5)):
			return false
		for r: float in [INNER_PROBE_RADIUS, MATERIAL_PROBE_RADIUS]:
			for k in 8:
				var ang := TAU * float(k) / 8.0
				var probe := Vector3(p.x + cos(ang) * r, p.y + h, p.z + sin(ang) * r)
				if forbidden.has(g.get_material(probe, 0.5)):
					return false
	return true


static func _is_footing_ring_clear(g: CityTerrainGenerator, p: Vector3, forbidden: Array[int]) -> bool:
	if forbidden.has(g.get_material(p + Vector3.DOWN * 0.25, 0.5)):
		return false
	if forbidden.has(g.get_material(p + Vector3.UP * 0.25, 0.5)):
		return false
	for r: float in [INNER_PROBE_RADIUS, MATERIAL_PROBE_RADIUS]:
		for k in 8:
			var ang := TAU * float(k) / 8.0
			var ox := cos(ang) * r
			var oz := sin(ang) * r
			if forbidden.has(g.get_material(Vector3(p.x + ox, p.y - 0.25, p.z + oz), 0.5)):
				return false
			if forbidden.has(g.get_material(Vector3(p.x + ox, p.y + 0.5, p.z + oz), 0.5)):
				return false
	return true


static func _find_anchor_island(pois: Array) -> int:
	var best_idx := -1
	var best_dist := INF
	for i in pois.size():
		var poi: Dictionary = pois[i]
		if poi.get("kind", &"") != &"island":
			continue
		var c: Vector3 = (poi.aabb as AABB).get_center()
		var d := Vector2(c.x, c.z).length()
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


static func _place_anchor_island(out: Array[Dictionary], g: CityTerrainGenerator, poi: Dictionary,
		rng: RandomNumberGenerator, chests: Array[Vector3], all_landmarks: Array[Vector3],
		hazard_landmarks: Array[Vector3], timber_chests: Array[Vector3]) -> void:
	var box: AABB = poi.aabb
	var center := box.get_center()
	var y_lo := maxf(box.position.y, DRY_MIN_Y)
	var y_hi := box.end.y
	var y_mid := lerpf(y_lo, y_hi, 0.55)
	var to_origin := _flat_dir(-center, Vector3.FORWARD)
	for slot in ANCHOR_TRIO.size():
		var kind: StringName = ANCHOR_TRIO[slot]
		var at := Vector3.INF
		var app := to_origin
		match kind:
			&"brazier":
				at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, y_lo, y_mid, timber_chests, to_origin)
				if at == Vector3.INF:
					at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, y_lo, y_hi, timber_chests, to_origin)
				app = to_origin
			&"rubber_pad":
				at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks,
					lerpf(y_lo, y_hi, 0.2), lerpf(y_lo, y_hi, 0.85), timber_chests)
				app = _flat_dir(center - at, to_origin) if at != Vector3.INF else to_origin
			&"fuel_drum":
				at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, y_lo, y_hi, timber_chests, -to_origin)
				app = -to_origin
		if at == Vector3.INF:
			at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, y_lo, y_hi, timber_chests)
		if at != Vector3.INF:
			out.append({"kind": kind, "at": at, "approach": app})
		elif kind == &"brazier":
			_try_safe_fallback(out, g, poi, rng, chests, all_landmarks, hazard_landmarks, timber_chests, y_lo, y_hi)


static func _place_poi_scatter(out: Array[Dictionary], g: CityTerrainGenerator, poi: Dictionary,
		pk: StringName, rng: RandomNumberGenerator, chests: Array[Vector3], all_landmarks: Array[Vector3],
		hazard_landmarks: Array[Vector3], timber_chests: Array[Vector3]) -> void:
	var budget := (3 + (rng.randi() % 2)) if (pk == &"ship" or pk == &"spire") else (2 + (rng.randi() % 2))
	var box: AABB = poi.aabb
	var center := box.get_center()
	var y_lo := maxf(box.position.y, DRY_MIN_Y)
	var y_hi := box.end.y
	if y_hi < y_lo:
		return
	var bands: Array[Vector2] = _elevation_bands(pk, y_lo, y_hi, budget)
	var pool: Array = POOLS[pk]
	for i in budget:
		var band: Vector2 = bands[i % bands.size()]
		var kind := _roll_kind(pool, rng)
		var at := _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, band.x, band.y, timber_chests)
		if at == Vector3.INF and (band.x > y_lo or band.y < y_hi):
			at = _find_flat_footing(g, poi, rng, kind, out, chests, all_landmarks, hazard_landmarks, y_lo, y_hi, timber_chests)
		if at != Vector3.INF:
			out.append({"kind": kind, "at": at, "approach": _flat_dir(center - at, Vector3.FORWARD)})
		elif kind == &"spark_box" or kind == &"brazier":
			_try_safe_fallback(out, g, poi, rng, chests, all_landmarks, hazard_landmarks, timber_chests, y_lo, y_hi)


static func _try_safe_fallback(out: Array[Dictionary], g: CityTerrainGenerator, poi: Dictionary,
		rng: RandomNumberGenerator, chests: Array[Vector3], all_landmarks: Array[Vector3],
		hazard_landmarks: Array[Vector3], timber_chests: Array[Vector3], y_lo: float, y_hi: float) -> void:
	var center := (poi.aabb as AABB).get_center()
	for fb: StringName in SAFE_FALLBACKS:
		var at := _find_flat_footing(g, poi, rng, fb, out, chests, all_landmarks, hazard_landmarks, y_lo, y_hi, timber_chests)
		if at != Vector3.INF:
			out.append({"kind": fb, "at": at, "approach": _flat_dir(center - at, Vector3.FORWARD)})
			return


static func _elevation_bands(pk: StringName, y_lo: float, y_hi: float, budget: int) -> Array[Vector2]:
	var span := y_hi - y_lo
	if span < 6.0 or (pk != &"ruin_cluster" and pk != &"wall" and pk != &"spire"):
		return [Vector2(y_lo, y_hi)]
	if budget >= 3:
		return [
			Vector2(y_lo, y_lo + span * 0.42),
			Vector2(y_lo + span * 0.30, y_lo + span * 0.72),
			Vector2(y_lo + span * 0.58, y_hi),
		]
	return [
		Vector2(y_lo, y_lo + span * 0.52),
		Vector2(y_lo + span * 0.42, y_hi),
	]


static func _roll_kind(pool: Array, rng: RandomNumberGenerator) -> StringName:
	var total := 0
	for item_v in pool:
		total += int((item_v as Dictionary).w)
	var pick := rng.randi() % maxi(total, 1)
	var acc := 0
	for item_v in pool:
		var item: Dictionary = item_v
		acc += int(item.w)
		if pick < acc:
			return item.kind
	return (pool[0] as Dictionary).kind


static func _find_flat_footing(g: CityTerrainGenerator, poi: Dictionary, rng: RandomNumberGenerator,
		kind: StringName, placed: Array[Dictionary], chests: Array[Vector3], all_landmarks: Array[Vector3],
		hazard_landmarks: Array[Vector3], y_band_lo: float, y_band_hi: float, timber_chests: Array[Vector3] = [],
		bias_dir := Vector3.ZERO) -> Vector3:
	var box: AABB = poi.aabb
	var max_delta := SHIP_FLAT_MAX_DELTA if poi.get("kind", &"") == &"ship" else FLAT_MAX_DELTA
	var y_lo := maxf(y_band_lo, DRY_MIN_Y)
	if y_band_hi < y_lo:
		return Vector3.INF
	var pad_x := minf(INWARD_MARGIN, maxf(box.size.x * 0.25, 0.0))
	var pad_z := minf(INWARD_MARGIN, maxf(box.size.z * 0.25, 0.0))
	var x_lo := box.position.x + pad_x
	var x_hi := box.end.x - pad_x
	var z_lo := box.position.z + pad_z
	var z_hi := box.end.z - pad_z
	if x_hi <= x_lo or z_hi <= z_lo:
		return Vector3.INF
	var center := box.get_center()
	var has_bias := bias_dir.length_squared() > 1e-6
	var bias := bias_dir.normalized() if has_bias else Vector3.ZERO

	var sampled := 0
	var tries := 0
	while sampled < SCAN_ATTEMPTS and tries < SCAN_ATTEMPTS * 3:
		tries += 1
		var cx := rng.randf_range(x_lo, x_hi)
		var cz := rng.randf_range(z_lo, z_hi)
		if has_bias:
			var offset := Vector3(cx - center.x, 0.0, cz - center.z)
			if offset.dot(bias) < 0.0:
				continue
		sampled += 1
		var p := _surface_at(g, cx, cz, y_lo, y_band_hi)
		if p == Vector3.INF:
			continue
		if not _is_flat(g, p, max_delta):
			continue
		if not _is_spaced_ok(kind, p, placed, chests, all_landmarks, hazard_landmarks, timber_chests):
			continue
		if not is_footing_safe_for(g, kind, p):
			continue
		return p
	return Vector3.INF


static func _surface_at(g: CityTerrainGenerator, x: float, z: float, y_lo: float, y_hi: float) -> Vector3:
	var lo := maxf(y_lo, DRY_MIN_Y)
	var y := y_hi
	while y >= lo:
		var p := Vector3(x, y, z)
		if g.is_solid(p) and not g.is_solid(p + Vector3.UP * HEADROOM_LOW) and not g.is_solid(p + Vector3.UP * HEADROOM_HIGH):
			var solid_y := y
			var air_y := y + SURFACE_STEP
			if air_y <= y_hi and not g.is_solid(Vector3(x, air_y, z)):
				for _i in 4:
					var mid := (solid_y + air_y) * 0.5
					if g.is_solid(Vector3(x, mid, z)):
						solid_y = mid
					else:
						air_y = mid
				return Vector3(x, solid_y, z)
			return p
		y -= SURFACE_STEP
	return Vector3.INF


static func _is_flat(g: CityTerrainGenerator, p: Vector3, max_delta := FLAT_MAX_DELTA) -> bool:
	var y_lo := maxf(p.y - max_delta, 0.0)
	var y_hi := p.y + max_delta
	for d: Vector2 in [Vector2(FLAT_RADIUS, 0.0), Vector2(-FLAT_RADIUS, 0.0),
			Vector2(0.0, FLAT_RADIUS), Vector2(0.0, -FLAT_RADIUS)]:
		var nx := p.x + d.x
		var nz := p.z + d.y
		var found := false
		var y := y_hi
		while y >= y_lo - 0.001:
			var np := Vector3(nx, y, nz)
			if g.is_solid(np) and not g.is_solid(np + Vector3.UP * HEADROOM_LOW):
				if absf(np.y - p.y) <= max_delta:
					found = true
					break
			y -= 0.15
		if not found:
			return false
	return true


static func _is_spaced_ok(kind: StringName, p: Vector3, placed: Array[Dictionary],
		chests: Array[Vector3], all_landmarks: Array[Vector3], hazard_landmarks: Array[Vector3],
		timber_chests: Array[Vector3]) -> bool:
	for e: Dictionary in placed:
		var q: Vector3 = e.at
		if Vector2(p.x - q.x, p.z - q.z).length() < MIN_SPACING:
			return false
		var q_kind: StringName = e.kind
		if _is_explosive_kind(kind) and _is_igniter_kind(q_kind):
			if p.distance_to(q) < REACTIVE_SAFE_DIST:
				return false
		elif _is_igniter_kind(kind) and _is_explosive_kind(q_kind):
			if p.distance_to(q) < REACTIVE_SAFE_DIST:
				return false
	for lm: Vector3 in all_landmarks:
		if Vector2(p.x - lm.x, p.z - lm.z).length() < MIN_SPACING:
			return false
	for c: Vector3 in chests:
		if p.distance_to(c) < CHEST_SPACING:
			return false
	if _is_explosive_kind(kind):
		for lm: Vector3 in hazard_landmarks:
			if p.distance_to(lm) < REACTIVE_SAFE_DIST:
				return false
	elif kind == &"brazier":
		for tc: Vector3 in timber_chests:
			if absf(p.y - tc.y) <= 8.0 and Vector2(p.x - tc.x, p.z - tc.z).length() < TIMBER_CHEST_SPACING:
				return false
	return true


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var h := Vector3(v.x, 0.0, v.z)
	if h.length_squared() < 1e-6:
		return fallback
	return h.normalized()


func _on_tile_toy_exiting(site_id: StringName, toy: ToyProp) -> void:
	if is_instance_valid(toy) and toy.depleted:
		_depleted_ids[site_id] = true


func _process(dt: float) -> void:
	if not _tile_queue.is_empty() and city != null and WorldHazards.claim_tile_frame():
		var queued: Vector2i = _tile_queue.pop_front()
		if not _loaded_tiles.has(queued):
			_enter_tile(queued, city.flood.level if city.flood != null else -1e9)
	super._process(dt)
	_proxy_clock += dt
	if _proxy_clock < 0.5:
		return
	_proxy_clock = 0.0
	if city == null:
		return
	var flood_level := city.flood.level if city.flood != null else -1e9
	for key in _proxies.keys():
		var idx := int(key)
		var proxy: Variant = _proxies.get(idx)
		if not is_instance_valid(proxy) or not (proxy is Node3D):
			_proxies.erase(idx)
			continue
		var at: Vector3 = (proxy as Node3D).position
		if flood_level > at.y + 1.5:
			(proxy as Node3D).free()
			_proxies.erase(idx)
			_waiting.erase(idx)
	if city.generator != null and city.world != null:
		_stream_tiles(flood_level)


func _stream_tiles(flood_level: float) -> void:
	var pitch := city.generator.get_tile_pitch()
	if pitch <= 0.0:
		return
	var players := get_tree().get_nodes_in_group(&"player")
	if players.is_empty():
		return
	var player_positions: Array[Vector3] = []
	for node in players:
		if node is Node3D and is_instance_valid(node):
			player_positions.append((node as Node3D).global_position)
	if player_positions.is_empty():
		return

	var enter_dist := float(TILE_RADIUS) * pitch + pitch * 0.5
	var enter_sq := enter_dist * enter_dist
	var evict_sq := EVICT_DIST * EVICT_DIST
	var far := {} # Vector2i -> squared distance; tiles close by enter at once, the rest one a frame
	var urgent_sq := 2.25 * pitch * pitch
	for p in player_positions:
		var base_gx := int(floor(p.x / pitch))
		var base_gz := int(floor(p.z / pitch))
		var p_xz := Vector2(p.x, p.z)
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			for dz in range(-TILE_RADIUS, TILE_RADIUS + 1):
				var tile := Vector2i(base_gx + dx, base_gz + dz)
				if _loaded_tiles.has(tile):
					continue
				var ctr := Vector2((float(tile.x) + 0.5) * pitch, (float(tile.y) + 0.5) * pitch)
				if p_xz.distance_squared_to(ctr) > enter_sq:
					continue
				var d := p_xz.distance_squared_to(ctr)
				if d <= urgent_sq:
					_enter_tile(tile, flood_level)
				else:
					far[tile] = minf(d, far.get(tile, INF))
	_tile_queue.assign(far.keys())
	_tile_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return far[a] < far[b])

	var to_evict: Array[Vector2i] = []
	for tile_v in _loaded_tiles:
		var tile: Vector2i = tile_v
		var ctr := Vector2((float(tile.x) + 0.5) * pitch, (float(tile.y) + 0.5) * pitch)
		var keep := false
		for p in player_positions:
			if Vector2(p.x, p.z).distance_squared_to(ctr) <= evict_sq:
				keep = true
				break
		if not keep:
			to_evict.append(tile)
	for tile in to_evict:
		_evict_tile(tile, player_positions)
	_prune_detached_toys(player_positions)

	var near_sq := NEAR * NEAR
	_promote_site_entries(_poi_toy_entries, player_positions, near_sq, flood_level)
	_promote_site_entries(_tile_entries, player_positions, near_sq, flood_level)


func _promote_site_entries(entries: Dictionary, player_positions: Array[Vector3], near_sq: float, flood_level: float) -> void:
	for sid_v in entries:
		var sid: StringName = sid_v
		if _depleted_ids.has(sid):
			continue
		var e: Dictionary = entries[sid]
		var live: Variant = e.get("live")
		if live != null and is_instance_valid(live):
			continue
		e["live"] = null
		var at: Vector3 = e.at
		if e.get("slot", &"") != &"encased" and flood_level > at.y + 1.5:
			continue
		var in_range := false
		for p in player_positions:
			if p.distance_squared_to(at) < near_sq:
				in_range = true
				break
		if not in_range:
			continue
		if not city.world.is_area_ready(AABB(at - Vector3(2.0, 2.0, 2.0), Vector3(4.0, 4.0, 4.0)), true):
			continue
		_spawn_tile_toy(e)


func _prune_detached_toys(player_positions: Array[Vector3]) -> void:
	var evict_sq := EVICT_DIST * EVICT_DIST
	var keep: Array[ToyProp] = []
	for toy in _detached_toys:
		if toy == null or not is_instance_valid(toy) or toy.depleted:
			continue
		if toy.is_held() or _any_player_within_xz(toy.global_position, player_positions, evict_sq):
			keep.append(toy)
		else:
			toy.free()
	_detached_toys = keep


func _any_player_within_xz(pos: Vector3, player_positions: Array[Vector3], max_sq: float) -> bool:
	var pxz := Vector2(pos.x, pos.z)
	for p in player_positions:
		if pxz.distance_squared_to(Vector2(p.x, p.z)) <= max_sq:
			return true
	return false


func _enter_tile(tile: Vector2i, flood_level: float) -> void:
	var sites: Dictionary = city.generator.get_tile_sites(tile.x, tile.y)
	var ids: Array[StringName] = []
	if not sites.is_empty():
		var hazard_positions: Array[Vector3] = []
		for h_v in sites.get("hazards", []):
			hazard_positions.append((h_v as Dictionary).get("at", Vector3.ZERO))
		var placed_in_tile: Array[Dictionary] = []
		for t_v in sites.get("toys", []):
			var t: Dictionary = t_v
			var sid: StringName = t.get("id", &"")
			if sid == &"" or _depleted_ids.has(sid):
				continue
			var at: Vector3 = t.get("at", Vector3.ZERO)
			var slot: StringName = t.get("slot", &"open")
			var approach: Vector3 = t.get("approach", Vector3.FORWARD)
			var rng := RandomNumberGenerator.new()
			rng.seed = int(hash([city.generator.seed, sid]))
			var pool: Array = TILE_ENCASED_POOL if slot == &"encased" else TILE_OPEN_POOL
			var kind := _pick_tile_toy_kind(pool, tile, at, rng, placed_in_tile, hazard_positions)
			if kind == &"":
				continue
			var entry := {
				"id": sid,
				"kind": kind,
				"at": at,
				"approach": approach,
				"slot": slot,
				"tile": tile,
				"proxy": null,
				"live": null,
			}
			_tile_entries[sid] = entry
			placed_in_tile.append(entry)
			ids.append(sid)
			if flood_level <= at.y + 1.5:
				_ensure_proxy_root()
				var proxy := _instantiate_kind(kind)
				if proxy != null:
					proxy.position = at
					proxy.setup(city, approach, true)
					_proxy_root.add_child(proxy)
					_set_visibility_range(proxy)
					entry["proxy"] = proxy
	_loaded_tiles[tile] = ids


func _pick_tile_toy_kind(pool: Array, tile: Vector2i, at: Vector3, rng: RandomNumberGenerator,
		placed_in_tile: Array[Dictionary], hazard_positions: Array[Vector3]) -> StringName:
	var first := _roll_kind(pool, rng)
	if _is_tile_toy_safe(first, tile, at, placed_in_tile, hazard_positions):
		return first
	for item_v in pool:
		var candidate: StringName = (item_v as Dictionary).kind
		if candidate != first and _is_tile_toy_safe(candidate, tile, at, placed_in_tile, hazard_positions):
			return candidate
	return &""


func _is_tile_toy_safe(kind: StringName, tile: Vector2i, at: Vector3, placed_in_tile: Array[Dictionary],
		hazard_positions: Array[Vector3]) -> bool:
	if not _is_reactive_ok_vs_hazards(kind, tile, at, hazard_positions):
		return false
	if not is_position_reactive_safe(kind, at, HAZARD_SAFE_DIST):
		return false
	for other: Dictionary in placed_in_tile:
		if WorldHazards.is_reactive_pair(kind, other.kind) and at.distance_to(other.at) < HAZARD_SAFE_DIST:
			return false
	return true


func _is_reactive_ok_vs_hazards(kind: StringName, tile: Vector2i, at: Vector3, hazard_positions: Array[Vector3]) -> bool:
	if not _is_explosive_kind(kind) and not _is_igniter_kind(kind):
		return true
	if city != null and city.world_hazards != null:
		if not city.world_hazards.is_position_reactive_safe(kind, at, HAZARD_SAFE_DIST):
			return false
		if city.world_hazards.is_tile_loaded(tile):
			return true
	for hp: Vector3 in hazard_positions:
		if at.distance_to(hp) < HAZARD_SAFE_DIST:
			return false
	return true


func _evict_tile(tile: Vector2i, player_positions: Array[Vector3] = []) -> void:
	var active_players := player_positions
	if active_players.is_empty() and is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"player"):
			if node is Node3D and is_instance_valid(node):
				active_players.append((node as Node3D).global_position)
	var evict_sq := EVICT_DIST * EVICT_DIST
	var ids: Array = _loaded_tiles.get(tile, [])
	for sid_v in ids:
		var sid: StringName = sid_v
		if _tile_entries.has(sid):
			var e: Dictionary = _tile_entries[sid]
			var live: Variant = e.get("live")
			if live != null and is_instance_valid(live):
				if live is ToyProp:
					var toy := live as ToyProp
					if toy.depleted:
						_depleted_ids[sid] = true
						toy.free()
					elif toy.is_held() or (toy.global_position.distance_to(e.at) > RELOCATED_DIST \
							and _any_player_within_xz(toy.global_position, active_players, evict_sq)):
						_depleted_ids[sid] = true
						_detached_toys.append(toy)
					else:
						toy.free()
				else:
					(live as Node).free()
			e["live"] = null
			var proxy: Variant = e.get("proxy")
			if proxy != null and is_instance_valid(proxy):
				(proxy as Node).free()
			e["proxy"] = null
			_tile_entries.erase(sid)
	_loaded_tiles.erase(tile)


func _spawn_tile_toy(e: Dictionary) -> void:
	var sid: StringName = e.id
	var proxy: Variant = e.get("proxy")
	if proxy != null and is_instance_valid(proxy):
		(proxy as Node).free()
	e["proxy"] = null
	var prop := _instantiate_kind(e.get("kind", &""))
	if prop == null:
		return
	var is_encased: bool = e.get("slot", &"") == &"encased"
	prop.encased = is_encased
	prop.position = (e.at as Vector3) if is_encased else ((e.at as Vector3) + Vector3.UP * 0.12)
	prop.setup(city, e.get("approach", Vector3.FORWARD), false)
	prop.tree_exiting.connect(_on_tile_toy_exiting.bind(sid, prop))
	e["live"] = prop
	add_child(prop)


func _spawn(e: Dictionary) -> void:
	var idx := int(e.get("idx", -1))
	if _proxies.has(idx):
		var proxy: Variant = _proxies[idx]
		if is_instance_valid(proxy) and proxy is Node3D:
			(proxy as Node3D).free()
		_proxies.erase(idx)
	var prop := _instantiate_kind(e.get("kind", &""))
	if prop == null:
		return
	prop.position = e.at + Vector3.UP * 0.12
	prop.setup(city, e.get("approach", Vector3.FORWARD), false)
	add_child(prop)
