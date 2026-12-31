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
const PROXY_RANGE := 85.0
const PROXY_MARGIN := 15.0
const MIN_SPACING := 4.0 ## m horizontal between any two toys
const CHEST_SPACING := 2.5 ## m 3D between any toy and any chest spot
const REACTIVE_SAFE_DIST := 10.0 ## m 3D separating fuel_drum from brazier, spark_box, or hot/charged Landmarks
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
		{"kind": &"fuel_drum", "w": 40},
		{"kind": &"rubber_pad", "w": 30},
		{"kind": &"spark_box", "w": 20},
		{"kind": &"cryo_tank", "w": 10},
	],
	&"ruin_cluster": [
		{"kind": &"fuel_drum", "w": 25},
		{"kind": &"rubber_pad", "w": 25},
		{"kind": &"spark_box", "w": 20},
		{"kind": &"brazier", "w": 15},
		{"kind": &"cryo_tank", "w": 15},
	],
	&"wall": [
		{"kind": &"cryo_tank", "w": 30},
		{"kind": &"brazier", "w": 25},
		{"kind": &"fuel_drum", "w": 25},
		{"kind": &"rubber_pad", "w": 20},
	],
	&"floating_island": [
		{"kind": &"rubber_pad", "w": 35},
		{"kind": &"spark_box", "w": 25},
		{"kind": &"fuel_drum", "w": 20},
		{"kind": &"cryo_tank", "w": 20},
	],
	&"spire": [
		{"kind": &"rubber_pad", "w": 40},
		{"kind": &"cryo_tank", "w": 30},
		{"kind": &"spark_box", "w": 20},
		{"kind": &"fuel_drum", "w": 10},
	],
}

var _proxies := {} ## int plan index -> ToyProp distant proxy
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
	spawned = 0
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	for i in plan.size():
		var e: Dictionary = plan[i]
		e["idx"] = i
		plan[i] = e
		var kind: StringName = e.kind
		if not SCENES.has(kind):
			continue
		var proxy := (SCENES[kind] as PackedScene).instantiate() as ToyProp
		proxy.position = e.at
		proxy.setup(city, e.get("approach", Vector3.FORWARD), true)
		_set_visibility_range(proxy)
		_proxy_root.add_child(proxy)
		_proxies[i] = proxy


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
		&"fuel_drum":
			return _is_footing_ring_clear(g, p, FUEL_FORBIDDEN)
		_:
			return true


static func _is_upper_walls_clear(g: CityTerrainGenerator, p: Vector3, forbidden: Array[int]) -> bool:
	for h: float in [0.45, 1.05]:
		var center_probe := Vector3(p.x, p.y + h, p.z)
		if g.is_solid(center_probe) and forbidden.has(g.get_material(center_probe, 0.5)):
			return false
		for r: float in [INNER_PROBE_RADIUS, MATERIAL_PROBE_RADIUS]:
			for k in 8:
				var ang := TAU * float(k) / 8.0
				var probe := Vector3(p.x + cos(ang) * r, p.y + h, p.z + sin(ang) * r)
				if g.is_solid(probe) and forbidden.has(g.get_material(probe, 0.5)):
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
		if kind == &"fuel_drum" and (q_kind == &"brazier" or q_kind == &"spark_box"):
			if p.distance_to(q) < REACTIVE_SAFE_DIST:
				return false
		elif (kind == &"brazier" or kind == &"spark_box") and q_kind == &"fuel_drum":
			if p.distance_to(q) < REACTIVE_SAFE_DIST:
				return false
	for lm: Vector3 in all_landmarks:
		if Vector2(p.x - lm.x, p.z - lm.z).length() < MIN_SPACING:
			return false
	for c: Vector3 in chests:
		if p.distance_to(c) < CHEST_SPACING:
			return false
	if kind == &"fuel_drum":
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
		if city.flood.level > at.y + 1.5:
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
	var kind: StringName = e.get("kind", &"")
	if not SCENES.has(kind):
		return
	var prop := (SCENES[kind] as PackedScene).instantiate() as ToyProp
	prop.position = e.at + Vector3.UP * 0.12
	prop.setup(city, e.get("approach", Vector3.FORWARD), false)
	add_child(prop)
