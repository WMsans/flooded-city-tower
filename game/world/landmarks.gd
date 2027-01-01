class_name Landmarks
extends Loot
## Where a seed's carryable landmark ToyProps stand: a ShipBoilerToy on every ship, an IceCoreToy on every seawall,
## a HeavyBatteryToy on the Beacon Spire, and a CampfireToy on one island in three. Renders 85 m distant proxies and
## swaps to live RigidBody3D ToyProps within Loot.NEAR (40 m).

signal laid

const SCENES := {
	&"embers": preload("res://game/world/toys/campfire_toy.tscn"),
	&"boiler": preload("res://game/world/toys/ship_boiler_toy.tscn"),
	&"cryo": preload("res://game/world/toys/ice_core_toy.tscn"),
	&"mast": preload("res://game/world/toys/heavy_battery_toy.tscn"),
}
const DROWN_HEIGHT := 0.7 ## m above footing at which non-buoyant landmarks are considered drowned
const PROXY_RANGE := 85.0
const PROXY_MARGIN := 15.0
const DRY_MIN_Y := 1.2
const SURFACE_STEP := 0.25
const HEADROOM_LOW := 0.7
const HEADROOM_HIGH := 1.6
const FLAT_RADIUS := 0.55
const FLAT_MAX_DELTA := 0.35
const SHIP_FLAT_MAX_DELTA := 0.45
const CHEST_SPACING := 2.5
const RING_STEP := 2.5
const MAX_RINGS := 8
const HOT_SIDE_FORBIDDEN: Array[int] = [Mat.TIMBER, Mat.ICE, Mat.SNOW, Mat.FUEL, Mat.CHAR]

var _proxies := {} ## int plan index -> ToyProp distant proxy
var _live := {} ## int plan index -> ToyProp live body
var _proxy_root: Node3D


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
	_live.clear()
	spawned = 0
	_clock = 0.0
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
		proxy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it rides the flood in _process
		proxy.setup(city, e.get("approach", Vector3.FORWARD), true)
		_set_visibility_range(proxy)
		_proxy_root.add_child(proxy)
		_proxies[i] = proxy
	laid.emit()


## Returns the live spawned ToyProp for `plan_idx`, or null if unspawned, freed, or depleted.
func live_toy(plan_idx: int) -> ToyProp:
	var toy: Variant = _live.get(plan_idx)
	if is_instance_valid(toy) and toy is ToyProp and not (toy as ToyProp).depleted:
		return toy as ToyProp
	return null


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


## The layout for a city: [{kind: &"boiler" | &"cryo" | &"mast" | &"embers", at: Vector3, approach: Vector3}].
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chests: Array[Vector3] = []
	for spot_v in g.get_chest_spots():
		var spot: Dictionary = spot_v
		chests.append(spot.get("at", Vector3.ZERO) as Vector3)
	for e in pick(g.get_pois()):
		var at := _stand(g, e, chests)
		var app := _flat_dir(-at, Vector3.FORWARD)
		out.append({"kind": e.kind, "at": at, "approach": app})
	return out


## Which place gets what: [{kind, aabb, poi_index, poi_kind}]. A kind with no place of its own goes on the nearest spare.
static func pick(pois: Array) -> Array[Dictionary]:
	var near: Array[Dictionary] = []
	for i in pois.size():
		var p: Dictionary = (pois[i] as Dictionary).duplicate()
		p["poi_index"] = i
		near.append(p) # nearest the middle first: the first spire is the Beacon
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _out(a) < _out(b))
	var out: Array[Dictionary] = []
	var spare: Array[Dictionary] = []
	var islands := 0
	var masted := false
	for p: Dictionary in near:
		var kind := &""
		match p.kind:
			&"ship":
				kind = &"boiler"
			&"wall":
				kind = &"cryo"
			&"spire":
				if not masted:
					kind = &"mast"
					masted = true
			&"island":
				if islands % 3 == 0:
					kind = &"embers"
				islands += 1
		if kind == &"":
			spare.append(p)
		else:
			out.append({"kind": kind, "aabb": p.aabb, "poi_index": int(p.poi_index), "poi_kind": p.kind})
	for kind: StringName in [&"boiler", &"cryo", &"mast"]:
		if not spare.is_empty() and not out.any(func(e: Dictionary) -> bool: return e.kind == kind):
			var p: Dictionary = spare.pop_front()
			out.append({"kind": kind, "aabb": p.aabb, "poi_index": int(p.poi_index), "poi_kind": p.kind})
	return out


## How far a place is from the middle of the city.
static func _out(poi: Dictionary) -> float:
	var c: Vector3 = (poi.aabb as AABB).get_center()
	return Vector2(c.x, c.z).length()


## Finds a dry, flat, well-spaced footing on `poi` for `kind`, preferring open plazas for island campfires and
## keeping hot landmarks clear of adjacent flammable/meltable walls at bowl height.
static func _stand(g: CityTerrainGenerator, poi: Dictionary, chests: Array[Vector3]) -> Vector3:
	var box: AABB = poi.aabb
	var kind: StringName = poi.kind
	var poi_kind: StringName = poi.get("poi_kind", &"")
	var max_delta := SHIP_FLAT_MAX_DELTA if poi_kind == &"ship" else FLAT_MAX_DELTA
	var check_hot := kind == &"embers" or kind == &"boiler"

	# Strict pass: prefer lower/mid dry plaza bands first for island campfires before scanning upper ruins.
	if kind == &"embers" and poi_kind == &"island":
		var plaza_hi := lerpf(box.position.y, box.end.y, 0.65)
		var plaza_p := _scan_rings(g, box, plaza_hi, chests, max_delta, true, check_hot)
		if plaza_p != Vector3.INF:
			return plaza_p

	var strict_p := _scan_rings(g, box, box.end.y, chests, max_delta, true, check_hot)
	if strict_p != Vector3.INF:
		return strict_p

	# Relaxed pass: dry footing with headroom and chest spacing (even if terrain is steeper/tighter).
	var relaxed_p := _scan_rings(g, box, box.end.y, chests, max_delta, false, false)
	if relaxed_p != Vector3.INF:
		return relaxed_p

	# Last-resort dry solid near center.
	var mid := box.get_center()
	for ring in MAX_RINGS:
		var count := 8 if ring > 0 else 1
		for k in count:
			var ang := TAU * float(k) / 8.0
			var cx := mid.x + cos(ang) * float(ring) * RING_STEP
			var cz := mid.z + sin(ang) * float(ring) * RING_STEP
			var y := box.end.y
			while y >= DRY_MIN_Y:
				var p := Vector3(cx, y, cz)
				if g.is_solid(p):
					return p
				y -= 0.5
	return Vector3(mid.x, maxf(box.end.y, DRY_MIN_Y), mid.z)


static func _scan_rings(g: CityTerrainGenerator, box: AABB, y_hi: float, chests: Array[Vector3],
		max_delta: float, require_flat: bool, check_hot_walls: bool) -> Vector3:
	if y_hi < DRY_MIN_Y:
		return Vector3.INF
	var mid := box.get_center()
	for ring in MAX_RINGS:
		var count := 8 if ring > 0 else 1
		var r := float(ring) * RING_STEP
		for k in count:
			var ang := TAU * float(k) / 8.0
			var cx := mid.x + cos(ang) * r
			var cz := mid.z + sin(ang) * r
			if ring > 0 and (cx < box.position.x + 0.5 or cx > box.end.x - 0.5
					or cz < box.position.z + 0.5 or cz > box.end.z - 0.5):
				continue
			var p := _surface_at(g, cx, cz, DRY_MIN_Y, y_hi)
			if p == Vector3.INF:
				continue
			if not _is_clear_of_chests(p, chests):
				continue
			if require_flat and not _is_flat(g, p, max_delta):
				continue
			if check_hot_walls and not _is_hot_walls_clear(g, p):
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
					var mid_y := (solid_y + air_y) * 0.5
					if g.is_solid(Vector3(x, mid_y, z)):
						solid_y = mid_y
					else:
						air_y = mid_y
				return Vector3(x, solid_y, z)
			return p
		y -= SURFACE_STEP
	return Vector3.INF


static func _is_flat(g: CityTerrainGenerator, p: Vector3, max_delta: float) -> bool:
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


static func _is_clear_of_chests(p: Vector3, chests: Array[Vector3]) -> bool:
	for c: Vector3 in chests:
		if p.distance_to(c) < CHEST_SPACING:
			return false
	return true


static func _is_hot_walls_clear(g: CityTerrainGenerator, p: Vector3) -> bool:
	for h: float in [0.5, 1.1]:
		for r: float in [0.85, 1.5]:
			for k in 8:
				var ang := TAU * float(k) / 8.0
				var probe := Vector3(p.x + cos(ang) * r, p.y + h, p.z + sin(ang) * r)
				if g.is_solid(probe) and HOT_SIDE_FORBIDDEN.has(g.get_material(probe, 0.5)):
					return false
	return true


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var h := Vector3(v.x, 0.0, v.z)
	if h.length_squared() < 1e-6:
		return fallback
	return h.normalized()


func _process(dt: float) -> void:
	_clock += dt
	if _clock < 0.5:
		return
	_clock = 0.0
	if city == null:
		return
	var flood_y := city.flood.level if city.flood != null else 0.0

	# Update proxies: float unvisited cryo proxies with rising floodwater; drown non-buoyant proxies.
	for key in _proxies.keys():
		var idx := int(key)
		var proxy: Variant = _proxies.get(idx)
		if not is_instance_valid(proxy) or not (proxy is Node3D):
			_proxies.erase(idx)
			continue
		if idx < 0 or idx >= plan.size():
			continue
		var e: Dictionary = plan[idx]
		var at: Vector3 = e.at
		if e.kind == &"cryo":
			if flood_y > at.y:
				at.y = flood_y
				e["at"] = at
				e["floating"] = true
				plan[idx] = e
				(proxy as Node3D).position.y = flood_y
		elif flood_y > at.y + 1.5:
			(proxy as Node3D).free()
			_proxies.erase(idx)
			_waiting.erase(idx)

	if _waiting.is_empty() or city.world == null:
		return
	var players := get_tree().get_nodes_in_group(&"player")
	if players.is_empty():
		return
	for i in _waiting.duplicate():
		var e: Dictionary = plan[i]
		var at: Vector3 = e.at
		var kind: StringName = e.get("kind", &"")
		if not players.any(func(p: Node3D) -> bool: return p.global_position.distance_to(at) < NEAR):
			continue
		var floating_cryo := kind == &"cryo" and (bool(e.get("floating", false)) or flood_y > at.y)
		if floating_cryo:
			at.y = maxf(at.y, flood_y)
			e["at"] = at
			e["floating"] = true
			plan[i] = e
		elif not city.world.is_area_ready(AABB(at - Vector3(2, 2, 2), Vector3(4, 4, 4)), true):
			continue
		_spawn(e)
		_waiting.erase(i)
		spawned += 1


func _spawn(e: Dictionary) -> void:
	var idx := int(e.get("idx", -1))
	if _proxies.has(idx):
		var proxy: Variant = _proxies[idx]
		if is_instance_valid(proxy) and proxy is Node3D:
			(proxy as Node3D).free()
		_proxies.erase(idx)
	var kind: StringName = e.get("kind", &"")
	if not SCENES.has(kind):
		return
	var prop := (SCENES[kind] as PackedScene).instantiate() as ToyProp
	var at: Vector3 = e.at
	var flood_y := city.flood.level if city != null and city.flood != null else 0.0
	if kind == &"cryo" and (bool(e.get("floating", false)) or flood_y > at.y):
		prop.position = Vector3(at.x, maxf(at.y, flood_y) - 0.12, at.z)
	else:
		prop.position = at + Vector3.UP * 0.12
	prop.setup(city, e.get("approach", Vector3.FORWARD), false)
	if idx >= 0:
		_live[idx] = prop
	add_child(prop)
