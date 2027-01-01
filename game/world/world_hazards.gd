class_name WorldHazards
extends Node
## Manages anchored POI hazards, edit-driven collapsibles, and rolling tile-window streaming
## (~120 m entry radius, 165 m eviction hysteresis) across SKYLINE and Open-Ocean tiles.
## Persistent _cleared_ids and _collapsed_ids ensure cleared hazards and collapsed structures
## never respawn or re-register on tile eviction and re-entry.

const TILE_RADIUS := 4 ## 4 * 30 m = 120 m active entry window around each player
const EVICT_DIST := 165.0 ## m horizontal hysteresis distance before evicting a tile
const NEAR := Loot.NEAR ## m from a player within which proxies promote to live instances
const REACTIVE_SAFE_DIST := 6.0 ## m minimum separation between igniters and explosives/fuel/thorn_vines
const RELOCATED_DIST := 25.0 ## m from spawn anchor before a live toy survives tile eviction
const SCAN_INTERVAL := 0.5 ## s (2 Hz)
const FUEL_VARIANT_CHANCE := 0.35 ## chance a SuspendedLoadHazard rolls the explosive fuel crate

const HAZARD_SCRIPTS := {
	&"thorn_vines": preload("res://game/world/hazards/thorn_vines_hazard.gd"),
	&"lava_pool": preload("res://game/world/hazards/lava_pool_hazard.gd"),
	&"arc_pylon": preload("res://game/world/hazards/arc_pylon_hazard.gd"),
	&"cryo_vent": preload("res://game/world/hazards/cryo_vent_hazard.gd"),
	&"oil_seep": preload("res://game/world/hazards/oil_seep_hazard.gd"),
	&"steam_leak": preload("res://game/world/hazards/steam_leak_hazard.gd"),
	&"brittle_slab": preload("res://game/world/hazards/brittle_slab_hazard.gd"),
	&"electrified_grate": preload("res://game/world/hazards/electrified_grate_hazard.gd"),
	&"suspended_load": preload("res://game/world/hazards/suspended_load_hazard.gd"),
	&"balance_beam": preload("res://game/world/hazards/balance_beam_hazard.gd"),
	&"wind_fan": preload("res://game/world/toys/wind_fan_toy.gd"),
	&"heavy_steel_cap": preload("res://game/world/toys/heavy_steel_cap_toy.gd"),
	&"pressure_tank": preload("res://game/world/toys/pressure_tank_toy.gd"),
}

const TOY_KINDS: Array[StringName] = [&"wind_fan", &"heavy_steel_cap", &"pressure_tank"]
const IGNITER_KINDS: Array[StringName] = [&"lava_pool", &"arc_pylon", &"electrified_grate", &"brazier", &"spark_box", &"campfire", &"ship_boiler"]
const EXPLOSIVE_KINDS: Array[StringName] = [&"oil_seep", &"pressure_tank", &"fuel_drum"]
const FLAMMABLE_KINDS: Array[StringName] = [&"thorn_vines"]

const SLOT_POOLS := {
	&"pit_cap": [&"heavy_steel_cap"],
	&"den_interior": [&"wind_fan", &"lava_pool", &"arc_pylon", &"thorn_vines", &"pressure_tank"],
	&"wall": [&"thorn_vines", &"cryo_vent", &"steam_leak", &"electrified_grate"],
	&"bridge_gap": [&"brittle_slab", &"balance_beam"],
	&"overhang": [&"suspended_load"],
	&"floor": [
		&"lava_pool",
		&"arc_pylon",
		&"cryo_vent",
		&"oil_seep",
		&"steam_leak",
		&"electrified_grate",
		&"thorn_vines",
		&"wind_fan",
		&"pressure_tank",
		&"heavy_steel_cap",
	],
	&"ocean_deck": [
		&"oil_seep",
		&"arc_pylon",
		&"steam_leak",
		&"cryo_vent",
		&"electrified_grate",
		&"thorn_vines",
		&"lava_pool",
		&"wind_fan",
		&"pressure_tank",
	],
}

@export var city: CityWorld

var _proxy_root: Node3D
var _live_root: Node3D
var _poi_entries: Dictionary = {} ## StringName site_id -> Dictionary entry
var _tile_queue: Array[Vector2i] = [] ## far tiles still to enter, nearest first
static var _tile_frame := -1 ## the process frame that last entered a queued tile, of any spawner
var _loaded_tiles: Dictionary = {} ## Vector2i -> {entries: Array[Dictionary], collapsibles: Array[StringName]}
var _cleared_ids: Dictionary = {} ## StringName -> true (persists across eviction/re-entry)
var _collapsed_ids: Dictionary = {} ## StringName -> true (persists across eviction/re-entry)
var _collapsible_aabbs: Dictionary = {} ## StringName -> merged global AABB (support + upper)
var _detached_toys: Array[ToyProp] = [] ## live toys preserved when their spawn tile evicted
var _reactive_sites: Dictionary = {} ## StringName -> {at: Vector3, kind: StringName, fuel_variant: bool}
var _clock := 0.0


func _ready() -> void:
	pass # the city calls lay() once its seed is set


func _exit_tree() -> void:
	if is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.terrain_detached.is_connected(_on_terrain_detached):
			city.world.terrain_detached.disconnect(_on_terrain_detached)


func _ensure_roots() -> void:
	if _proxy_root == null or not is_instance_valid(_proxy_root):
		_proxy_root = Node3D.new()
		_proxy_root.name = &"Proxies"
		add_child(_proxy_root)
	if _live_root == null or not is_instance_valid(_live_root):
		_live_root = Node3D.new()
		_live_root.name = &"Live"
		add_child(_live_root)


## Clears all existing proxies, live nodes, tiles, and persistence maps, then loads POI hazards & collapsibles.
func lay() -> void:
	_ensure_roots()
	for child in _proxy_root.get_children():
		child.free()
	for child in _live_root.get_children():
		child.free()
	_poi_entries.clear()
	_loaded_tiles.clear()
	_tile_queue.clear()
	_cleared_ids.clear()
	_collapsed_ids.clear()
	_collapsible_aabbs.clear()
	_detached_toys.clear()
	_reactive_sites.clear()
	_clock = 0.0

	if city == null or city.generator == null or city.world == null:
		return
	if not city.world.terrain_detached.is_connected(_on_terrain_detached):
		city.world.terrain_detached.connect(_on_terrain_detached)
	city.world.clear_collapsibles()

	var poi_sites: Dictionary = city.generator.get_poi_sites()
	for c_v in poi_sites.get("collapsibles", []):
		var c: Dictionary = c_v
		var cid: StringName = c.get("id", &"")
		if cid == &"" or _collapsed_ids.has(cid):
			continue
		var sup: AABB = c.get("support_aabb", AABB())
		var up: AABB = c.get("upper_aabb", AABB())
		city.world.register_collapsible(cid, sup, up, float(c.get("threshold", 0.10)))
		_collapsible_aabbs[cid] = sup.merge(up)

	for h_v in poi_sites.get("hazards", []):
		var h: Dictionary = h_v
		var entry := _make_entry(h, Vector2i.ZERO, false)
		if entry.is_empty():
			continue
		var sid: StringName = entry.id
		_poi_entries[sid] = entry
		_track_reactive(entry)
		_spawn_proxy(entry)


## True when `tile` is currently loaded in this manager's rolling window.
func is_tile_loaded(tile: Vector2i) -> bool:
	return _loaded_tiles.has(tile)


## True when `box` does not intersect any currently registered collapsible structure bounds.
func is_box_clear_of_collapsibles(box: AABB) -> bool:
	for cid_v in _collapsible_aabbs:
		if _collapsed_ids.has(cid_v):
			continue
		var cabb: AABB = _collapsible_aabbs[cid_v]
		if cabb.intersects(box):
			return false
	return true


## True when placing `kind` at `pos` stays at least `min_dist` m away from incompatible active hazards.
func is_position_reactive_safe(kind: StringName, pos: Vector3, min_dist := REACTIVE_SAFE_DIST) -> bool:
	if not is_igniter(kind) and not is_explosive(kind) and not is_flammable(kind):
		return true
	var min_sq := min_dist * min_dist
	for sid in _reactive_sites:
		if _cleared_ids.has(sid):
			continue
		var rec: Dictionary = _reactive_sites[sid]
		var rkind: StringName = rec.kind
		var rpos: Vector3 = rec.at
		if is_reactive_pair(kind, rkind, false, bool(rec.fuel_variant)) and pos.distance_squared_to(rpos) < min_sq:
			return false
	return true


## Neutralizes any active POI hazard conflicting with a preserved reactive toy (e.g., Anchor Island ANCHOR_TRIO)
## within `min_dist` m by swapping it to a non-reactive hazard from its slot pool (or removing it if none exists).
func resolve_poi_conflict(kind: StringName, pos: Vector3, min_dist := REACTIVE_SAFE_DIST) -> int:
	if not is_igniter(kind) and not is_explosive(kind) and not is_flammable(kind):
		return 0
	var min_sq := min_dist * min_dist
	var conflicting: Array[StringName] = []
	for sid_v in _poi_entries:
		var sid: StringName = sid_v
		if not _reactive_sites.has(sid) or _cleared_ids.has(sid):
			continue
		var rec: Dictionary = _reactive_sites[sid]
		var rkind: StringName = rec.kind
		var rpos: Vector3 = rec.at
		if is_reactive_pair(kind, rkind, false, bool(rec.fuel_variant)) and pos.distance_squared_to(rpos) < min_sq:
			conflicting.append(sid)
	for sid in conflicting:
		_neutralize_poi_entry(sid)
	return conflicting.size()


func _neutralize_poi_entry(sid: StringName) -> void:
	if not _poi_entries.has(sid):
		return
	var entry: Dictionary = _poi_entries[sid]
	_free_proxy(entry)
	var live: Variant = entry.get("live")
	if live != null and is_instance_valid(live):
		(live as Node).free()
	entry["live"] = null
	_reactive_sites.erase(sid)

	var old_kind: StringName = entry.kind
	if old_kind == &"suspended_load" and bool(entry.fuel_variant):
		entry["fuel_variant"] = false
		_spawn_proxy(entry)
		return

	var pool: Array = SLOT_POOLS.get(entry.slot, SLOT_POOLS[&"floor"])
	var start := int(hash([city.generator.seed, sid, &"safe_swap"]))
	if start < 0:
		start = -start
	var safe_kind: StringName = &""
	if not pool.is_empty():
		start = start % pool.size()
		for offset in pool.size():
			var candidate: StringName = pool[(start + offset) % pool.size()]
			if not is_igniter(candidate) and not is_explosive(candidate) and not is_flammable(candidate):
				safe_kind = candidate
				break
	if safe_kind != &"" and HAZARD_SCRIPTS.has(safe_kind):
		entry["kind"] = safe_kind
		entry["fuel_variant"] = false
		entry["is_toy"] = _is_toy_kind(safe_kind)
		_spawn_proxy(entry)
	else:
		_poi_entries.erase(sid)
		_cleared_ids[sid] = true


static func is_igniter(kind: StringName) -> bool:
	return IGNITER_KINDS.has(kind)


static func is_explosive(kind: StringName) -> bool:
	return EXPLOSIVE_KINDS.has(kind)


static func is_flammable(kind: StringName) -> bool:
	return FLAMMABLE_KINDS.has(kind)


static func is_reactive_pair(a: StringName, b: StringName, a_fuel := false, b_fuel := false) -> bool:
	var a_hot := is_igniter(a)
	var b_hot := is_igniter(b)
	var a_vuln := is_explosive(a) or is_flammable(a) or a_fuel
	var b_vuln := is_explosive(b) or is_flammable(b) or b_fuel
	return (a_hot and b_vuln) or (b_hot and a_vuln)


static func _is_toy_kind(kind: StringName) -> bool:
	return TOY_KINDS.has(kind)


func _on_terrain_detached(_fragment: VoxelFragment, _edit_center: Vector3, collapsible_id: StringName) -> void:
	if collapsible_id != &"":
		_collapsed_ids[collapsible_id] = true


func _on_hazard_cleared(site_id: StringName) -> void:
	if site_id == &"":
		return
	_cleared_ids[site_id] = true
	_reactive_sites.erase(site_id)


func _on_toy_exiting(site_id: StringName, toy: ToyProp) -> void:
	if is_instance_valid(toy) and toy.depleted:
		_cleared_ids[site_id] = true
		_reactive_sites.erase(site_id)


## Whether a spawner may enter a queued tile now: one a frame between them all, so a row of new tiles is not one hitch.
static func claim_tile_frame() -> bool:
	var frame := Engine.get_process_frames()
	if frame == _tile_frame:
		return false
	_tile_frame = frame
	return true


func _process(dt: float) -> void:
	if not _tile_queue.is_empty() and claim_tile_frame():
		var queued: Vector2i = _tile_queue.pop_front()
		if not _loaded_tiles.has(queued):
			_enter_tile(queued)
	_clock += dt
	if _clock < SCAN_INTERVAL:
		return
	_clock = 0.0
	if city == null or city.generator == null or city.world == null:
		return
	var players := get_tree().get_nodes_in_group(&"player")
	if players.is_empty():
		return
	var pitch := city.generator.get_tile_pitch()
	if pitch <= 0.0:
		return

	var player_positions: Array[Vector3] = []
	for node in players:
		if node is Node3D and is_instance_valid(node):
			player_positions.append((node as Node3D).global_position)
	if player_positions.is_empty():
		return

	_stream_tiles(player_positions, pitch)
	_promote_entries(_poi_entries.values(), player_positions)
	for tile_data_v in _loaded_tiles.values():
		var tile_data: Dictionary = tile_data_v
		_promote_entries(tile_data.entries, player_positions)


func _stream_tiles(player_positions: Array[Vector3], pitch: float) -> void:
	var enter_dist := float(TILE_RADIUS) * pitch + pitch * 0.5
	var enter_sq := enter_dist * enter_dist
	var evict_sq := EVICT_DIST * EVICT_DIST

	# Enter new tiles inside the active window around each player: those close by at once, the rest queued.
	var far := {} # Vector2i -> squared distance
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
					_enter_tile(tile)
				else:
					far[tile] = minf(d, far.get(tile, INF))
	_tile_queue.assign(far.keys())
	_tile_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return far[a] < far[b])

	# Evict tiles strictly outside EVICT_DIST from every player.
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


func _enter_tile(tile: Vector2i) -> void:
	var sites: Dictionary = city.generator.get_tile_sites(tile.x, tile.y)
	var entries: Array[Dictionary] = []
	var collapsibles: Array[StringName] = []
	if not sites.is_empty():
		for c_v in sites.get("collapsibles", []):
			var c: Dictionary = c_v
			var cid: StringName = c.get("id", &"")
			if cid == &"" or _collapsed_ids.has(cid):
				continue
			var sup: AABB = c.get("support_aabb", AABB())
			var up: AABB = c.get("upper_aabb", AABB())
			city.world.register_collapsible(cid, sup, up, float(c.get("threshold", 0.10)))
			_collapsible_aabbs[cid] = sup.merge(up)
			collapsibles.append(cid)
		for h_v in sites.get("hazards", []):
			var h: Dictionary = h_v
			var sid: StringName = h.get("id", &"")
			if sid == &"" or _cleared_ids.has(sid):
				continue
			var entry := _make_entry(h, tile, true)
			if entry.is_empty():
				continue
			entries.append(entry)
			_track_reactive(entry)
			_spawn_proxy(entry)
	_loaded_tiles[tile] = {"entries": entries, "collapsibles": collapsibles}


func _evict_tile(tile: Vector2i, player_positions: Array[Vector3] = []) -> void:
	var active_players := player_positions
	if active_players.is_empty() and is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"player"):
			if node is Node3D and is_instance_valid(node):
				active_players.append((node as Node3D).global_position)
	var evict_sq := EVICT_DIST * EVICT_DIST
	var tile_data: Dictionary = _loaded_tiles.get(tile, {})
	for cid_v in tile_data.get("collapsibles", []):
		var cid: StringName = cid_v
		_collapsible_aabbs.erase(cid)
		city.world.unregister_collapsible(cid)
	for entry_v in tile_data.get("entries", []):
		var entry: Dictionary = entry_v
		var sid: StringName = entry.id
		var live: Variant = entry.get("live")
		if live != null and is_instance_valid(live):
			if live is ToyProp:
				var toy := live as ToyProp
				if toy.depleted:
					_cleared_ids[sid] = true
					toy.free()
				elif toy.is_held() or (toy.global_position.distance_to(entry.at) > RELOCATED_DIST \
						and _any_player_within_xz(toy.global_position, active_players, evict_sq)):
					_cleared_ids[sid] = true
					_detached_toys.append(toy)
				else:
					toy.free()
			elif live is WorldHazard:
				if (live as WorldHazard).cleared_flag:
					_cleared_ids[sid] = true
				(live as Node).free()
			else:
				(live as Node).free()
		entry["live"] = null
		var proxy: Variant = entry.get("proxy")
		if proxy != null and is_instance_valid(proxy):
			(proxy as Node).free()
		entry["proxy"] = null
		_reactive_sites.erase(sid)
	_loaded_tiles.erase(tile)


func _make_entry(h: Dictionary, tile: Vector2i, is_tile: bool) -> Dictionary:
	var sid: StringName = h.get("id", &"")
	if sid == &"" or _cleared_ids.has(sid):
		return {}
	var slot: StringName = h.get("slot", &"floor")
	var at: Vector3 = h.get("at", Vector3.ZERO)
	var normal: Vector3 = h.get("normal", Vector3.UP)
	var yaw := float(h.get("yaw", 0.0))

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash([city.generator.seed, sid, slot]))

	var pool: Array = SLOT_POOLS.get(slot, SLOT_POOLS[&"floor"])
	if pool.is_empty():
		return {}
	var kind := _pick_safe_kind(pool, at, rng)
	if kind == &"" or not HAZARD_SCRIPTS.has(kind):
		return {}

	var fuel_variant := false
	if kind == &"suspended_load" and rng.randf() < FUEL_VARIANT_CHANCE:
		# Avoid spawning a suspended fuel crate directly above an igniter.
		var crate_at := at + Vector3.UP * SuspendedLoadHazard.crate_offset_for_normal(normal)
		var toys_ok := city.toy_props == null or (
			city.toy_props.is_position_reactive_safe(&"fuel_drum", at, REACTIVE_SAFE_DIST) \
			and city.toy_props.is_position_reactive_safe(&"fuel_drum", crate_at, REACTIVE_SAFE_DIST)
		)
		if toys_ok and is_position_reactive_safe(&"fuel_drum", at) \
				and is_position_reactive_safe(&"fuel_drum", crate_at):
			fuel_variant = true

	return {
		"id": sid,
		"kind": kind,
		"slot": slot,
		"at": at,
		"normal": normal,
		"yaw": yaw,
		"fuel_variant": fuel_variant,
		"is_toy": _is_toy_kind(kind),
		"tile": tile,
		"is_tile": is_tile,
		"proxy": null,
		"live": null,
	}


func _pick_safe_kind(pool: Array, at: Vector3, rng: RandomNumberGenerator) -> StringName:
	var start := rng.randi() % pool.size()
	for offset in pool.size():
		var candidate: StringName = pool[(start + offset) % pool.size()]
		if not is_position_reactive_safe(candidate, at):
			continue
		if city != null and city.toy_props != null \
				and not city.toy_props.is_position_reactive_safe(candidate, at, REACTIVE_SAFE_DIST):
			continue
		return candidate
	return &""


func _track_reactive(entry: Dictionary) -> void:
	var kind: StringName = entry.kind
	var fuel_variant := bool(entry.fuel_variant)
	if is_igniter(kind) or is_explosive(kind) or is_flammable(kind) or fuel_variant:
		_reactive_sites[entry.id] = {
			"at": entry.at,
			"kind": kind,
			"fuel_variant": fuel_variant,
		}


func _spawn_proxy(entry: Dictionary) -> void:
	_ensure_roots()
	var kind: StringName = entry.kind
	var script_cls: GDScript = HAZARD_SCRIPTS.get(kind) as GDScript
	if script_cls == null:
		return
	var node: Node3D = script_cls.new() as Node3D
	if node == null:
		return
	var at: Vector3 = entry.at
	node.position = at
	if entry.is_toy:
		var yaw := float(entry.yaw)
		node.rotation = Vector3(0.0, yaw, 0.0)
		var approach := Vector3(-sin(yaw), 0.0, -cos(yaw))
		(node as ToyProp).setup(city, approach, true)
		_proxy_root.add_child(node)
		_set_visibility_range(node, WorldHazard.PROXY_RANGE, WorldHazard.PROXY_MARGIN)
	else:
		if kind == &"suspended_load" and entry.fuel_variant:
			(node as SuspendedLoadHazard).set_fuel_variant(true)
		(node as WorldHazard).setup(city, entry.id, entry.normal, float(entry.yaw), true)
		_proxy_root.add_child(node)
	entry["proxy"] = node


func _promote_entries(entries: Array, player_positions: Array[Vector3]) -> void:
	var near_sq := NEAR * NEAR
	for entry_v in entries:
		var entry: Dictionary = entry_v
		var sid: StringName = entry.id
		if _cleared_ids.has(sid):
			_free_proxy(entry)
			continue
		var live: Variant = entry.get("live")
		if live != null and is_instance_valid(live):
			continue
		entry["live"] = null
		var at: Vector3 = entry.at
		var in_range := false
		for p in player_positions:
			if p.distance_squared_to(at) < near_sq:
				in_range = true
				break
		if not in_range:
			continue
		if not city.world.is_area_ready(AABB(at - Vector3(2.0, 2.0, 2.0), Vector3(4.0, 4.0, 4.0)), true):
			continue
		_spawn_live(entry)


func _spawn_live(entry: Dictionary) -> void:
	_ensure_roots()
	_free_proxy(entry)
	var kind: StringName = entry.kind
	var script_cls: GDScript = HAZARD_SCRIPTS.get(kind) as GDScript
	if script_cls == null:
		return
	var node: Node3D = script_cls.new() as Node3D
	if node == null:
		return
	var sid: StringName = entry.id
	var at: Vector3 = entry.at
	if entry.is_toy:
		var yaw := float(entry.yaw)
		node.position = at + Vector3.UP * 0.12
		node.rotation = Vector3(0.0, yaw, 0.0)
		var approach := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var toy := node as ToyProp
		toy.setup(city, approach, false)
		toy.tree_exiting.connect(_on_toy_exiting.bind(sid, toy))
		_live_root.add_child(toy)
		entry["live"] = toy
	else:
		node.position = at
		var haz := node as WorldHazard
		if kind == &"suspended_load" and entry.fuel_variant:
			(haz as SuspendedLoadHazard).set_fuel_variant(true)
		haz.setup(city, sid, entry.normal, float(entry.yaw), false)
		haz.cleared.connect(_on_hazard_cleared)
		_live_root.add_child(haz)
		entry["live"] = haz


func _free_proxy(entry: Dictionary) -> void:
	var proxy: Variant = entry.get("proxy")
	if proxy != null and is_instance_valid(proxy):
		(proxy as Node).free()
	entry["proxy"] = null


static func _set_visibility_range(root: Node, dist: float, margin: float) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			gi.visibility_range_end = dist
			gi.visibility_range_end_margin = margin
		for c in n.get_children():
			stack.append(c)
