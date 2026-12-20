# tests/run.sh city
# The archipelago city generator: POI counts, open-water clearances, BotW sightlines, determinism.
extends TestLib

const S := 1.5 ## mirrors WORLD_SCALE in city_terrain.cpp: every overall size and distance, not the details
const SEEDS: Array[int] = [-1, 0, 7, 2147483648, 12345, 99, 4, 31337]

var g: CityTerrainGenerator


func _run() -> void:
	for s in SEEDS:
		g = CityTerrainGenerator.new()
		g.seed = s
		print("seed %d" % s)
		var pois := g.get_pois()
		var islands := _by_kind(pois, &"island")
		var ships := _by_kind(pois, &"ship")
		var walls := _by_kind(pois, &"wall")
		var floats := _by_kind(pois, &"floating_island")
		var spires := _by_kind(pois, &"spire")
		var ruins := _by_kind(pois, &"ruin_cluster")

		check(islands.size() >= 5 and islands.size() <= 6, "5-6 islands (%d)" % islands.size())
		check(ships.size() >= 4 and ships.size() <= 5, "4-5 ships (%d)" % ships.size())
		check(walls.size() >= 3 and walls.size() <= 4, "3-4 huge walls (%d)" % walls.size())
		check(floats.size() >= 5 and floats.size() <= 6, "5-6 floating islands (%d)" % floats.size())
		check(spires.size() == 2, "2 beacon spires (%d)" % spires.size())
		check(ruins.size() >= 4 and ruins.size() <= 5, "4-5 ruin clusters (%d)" % ruins.size())

		_check_clearances(pois)
		_check_world_progression(pois)
		_check_poi_geometry(islands, ships, walls, floats, spires, ruins)
		_check_scatter(pois)
		_check_spawns(spires)

	var t0 := Time.get_ticks_msec()
	var fresh := CityTerrainGenerator.new()
	fresh.seed = 424242 # a seed no other check has built yet
	fresh.get_spawn_points(&"crate")
	check(Time.get_ticks_msec() - t0 < 3000, "crate spawn points found in under 3 s (%d ms)" % (Time.get_ticks_msec() - t0))

	var a := CityTerrainGenerator.new()
	var b := CityTerrainGenerator.new()
	a.seed = 5
	b.seed = 6
	check(a.get_pois() != b.get_pois(), "two seeds are two cities")
	b.seed = 5
	check(a.get_pois() == b.get_pois(), "one seed is one city")


func _by_kind(pois: Array, kind: StringName) -> Array:
	return pois.filter(func(p: Dictionary) -> bool: return p.kind == kind)


func _box_gap_2d(a: AABB, b: AABB) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dz := maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))
	return sqrt(dx * dx + dz * dz)


func _box_gap_3d(a: AABB, b: AABB) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	var dz := maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z))
	return sqrt(dx * dx + dy * dy + dz * dz)


func _check_clearances(pois: Array) -> void:
	var bad_bounds := 0
	var bad_center := 0
	var bad_sea_gap := 0
	var bad_float_gap := 0
	var clear_box := AABB(Vector3(-18, -20, -18), Vector3(36, 200, 36))
	for i in pois.size():
		var a: AABB = pois[i].aabb
		if not a.size.is_finite() or a.size.x <= 1.0 or a.size.y <= 1.0 or a.size.z <= 1.0:
			bad_bounds += 1
		if a.intersects(clear_box):
			bad_center += 1
		for j in range(i + 1, pois.size()):
			var b: AABB = pois[j].aabb
			var fa: bool = pois[i].kind == &"floating_island"
			var fb: bool = pois[j].kind == &"floating_island"
			if fa or fb:
				if _box_gap_3d(a, b) < 19.5 * S:
					bad_float_gap += 1
			else:
				if _box_gap_2d(a, b) < 27.5 * S:
					bad_sea_gap += 1
	check(bad_bounds == 0, "all POI bounds finite and non-zero (%d bad)" % bad_bounds)
	check(bad_center == 0, "no POI invades foundation clear zone (%d bad)" % bad_center)
	check(bad_sea_gap == 0, "sea-level POIs have >= 28 m x S water gap (%d bad)" % bad_sea_gap)
	check(bad_float_gap == 0, "floating islands have >= 20 m x S 3D clearance (%d bad)" % bad_float_gap)


func _avg_dist(pts: PackedVector3Array) -> float:
	if pts.is_empty():
		return 0.0
	var s := 0.0
	for p: Vector3 in pts:
		s += Vector2(p.x, p.z).length()
	return s / pts.size()


func _check_world_progression(pois: Array) -> void:
	# POIs spread far beyond the starter spawn ring (not clustered only around (0, 0)).
	var max_dist := 0.0
	var far_pois := 0
	for p: Dictionary in pois:
		var c: Vector3 = p.center
		var d := Vector2(c.x, c.z).length()
		max_dist = maxf(max_dist, d)
		if d >= 280.0 * S:
			far_pois += 1
	check(max_dist >= 380.0 * S, "POIs extend far beyond spawn (max %.0f m)" % max_dist)
	check(far_pois >= 6, "at least 6 high-stake POIs sit >= 280 m x S from spawn (%d)" % far_pois)

	# Distance-scaled rewards: high-tier crates sit farther from spawn on average than low-tier crates.
	var low_d := _avg_dist(g.get_spawn_points(&"crate_low"))
	var high_d := _avg_dist(g.get_spawn_points(&"crate_high"))
	check(high_d > low_d + 60.0 * S, "crate_high avg dist (%.0f m) > crate_low avg dist (%.0f m) + 60 m x S" % [high_d, low_d])

	# World-wide dense building-triangle field: solid buildings exist both near/mid (80-240 m) and far (280-600 m),
	# with open water channels remaining navigable between ridges.
	var mid_solid := 0
	var far_solid := 0
	var open_water := 0
	for i in 36:
		var ang := i * TAU / 36.0
		for r: float in [110.0 * S, 170.0 * S, 220.0 * S]:
			if g.is_solid(Vector3(cos(ang) * r, 12.0 * S, sin(ang) * r)):
				mid_solid += 1
			else:
				open_water += 1
		for r: float in [320.0 * S, 440.0 * S, 560.0 * S]:
			if g.is_solid(Vector3(cos(ang) * r, 12.0 * S, sin(ang) * r)):
				far_solid += 1
	check(mid_solid >= 6, "dense building-triangle ranges exist in mid-field (%d hits)" % mid_solid)
	check(far_solid >= 6, "dense building-triangle ranges continue far from spawn (%d hits)" % far_solid)
	check(open_water >= 30, "open-water channels remain navigable between building ranges (%d open)" % open_water)

	# Guidance towers (Beacon Spires) remain clearly visible above surrounding ridges from spawn.
	var eye := Vector3(0, 3.7, 0)
	var spires := _by_kind(pois, &"spire")
	var spires_seen := 0
	for sp: Dictionary in spires:
		var sb: AABB = sp.aabb
		var top := Vector3(sp.center.x, sb.end.y + 1.0, sp.center.z)
		var n := maxi(2, int(eye.distance_to(top)))
		var blocked := false
		for i in range(1, n):
			var q := eye.lerp(top, float(i) / n)
			if sb.has_point(q): # reached the spire itself: its own masts do not hide it
				break
			if g.is_solid(q):
				blocked = true
				break
		if not blocked:
			spires_seen += 1
	check(spires_seen == spires.size(), "all beacon spires visible from spawn (%d/%d)" % [spires_seen, spires.size()])


func _check_poi_geometry(islands: Array, ships: Array, walls: Array, floats: Array, spires: Array, ruins: Array) -> void:
	# Islands and ruin clusters have solid (non-hollow) interiors.
	for r: Dictionary in ruins:
		var c: Vector3 = r.center
		check(g.is_solid(Vector3(c.x, 8.0, c.z)), "ruin cluster core is solid")
	for isl: Dictionary in islands:
		var c: Vector3 = isl.center
		check(g.is_solid(Vector3(c.x, 2.0, c.z)), "island plinth is solid")

	# Floating islands: solid core, tapered air corners at bottom, open air 12 m below, unclipped XZ rim, solid in far LOD.
	for fl: Dictionary in floats:
		var b: AABB = fl.aabb
		var c: Vector3 = fl.center
		var core := Vector3(c.x, b.position.y + b.size.y * 0.6, c.z)
		check(g.is_solid(core), "floating island core is solid")
		check(not g.is_solid(Vector3(c.x, b.position.y - 12.0, c.z)), "floating island has open air 12 m below")
		check(not g.is_solid(Vector3(b.position.x + 1.0, b.position.y + 1.0, b.position.z + 1.0)), "floating island underside tapers")
		var rim_y := b.position.y + b.size.y * 0.6
		var rim_clipped := g.is_solid(Vector3(b.position.x + 0.1, rim_y, c.z)) \
			or g.is_solid(Vector3(b.end.x - 0.1, rim_y, c.z)) \
			or g.is_solid(Vector3(c.x, rim_y, b.position.z + 0.1)) \
			or g.is_solid(Vector3(c.x, rim_y, b.end.z - 0.1))
		check(not rim_clipped, "floating island rim is not clipped at AABB edge")
		check(g.is_solid_lod(core, 2.0) and g.is_solid_lod(core, 4.0), "floating island visible in far LOD")

	# Beacon Spires: solid shaft at y=20, 60, crown, tapered air at top corners, solid in far LOD.
	for spire: Dictionary in spires:
		var sb: AABB = spire.aabb
		var sc: Vector3 = spire.center
		check(g.is_solid(Vector3(sc.x, 20.0 * S, sc.z)), "spire solid at y=20 x S")
		check(g.is_solid(Vector3(sc.x, 60.0 * S, sc.z)), "spire solid at y=60 x S")
		check(g.is_solid(Vector3(sc.x, sp_roof(spire) - 18.0 * S - 1.0, sc.z)), "spire solid just under its crown")
		check(not g.is_solid(Vector3(sb.position.x + 1.0, sb.end.y - 2.0, sb.position.z + 1.0)), "spire tapers above crown")
		check(g.is_solid_lod(Vector3(sc.x, 60.0 * S, sc.z), 2.0) and g.is_solid_lod(Vector3(sc.x, 60.0 * S, sc.z), 4.0), "spire visible in far LOD")
		_check_collars(sp_roof(spire), sc, spire.yaw)

	# Huge Walls: solid across >= 36 m horizontal span at y=30 along their long axis, solid in far LOD.
	for w: Dictionary in walls:
		var wb: AABB = w.aabb
		var wc: Vector3 = w.center
		var half_len := maxf(wb.size.x, wb.size.z) * 0.5
		var best_span := 0
		for a_idx in 8:
			var ang := a_idx * PI / 8.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var span := 0
			var d := -half_len
			while d <= half_len:
				if g.is_solid(Vector3(wc.x + dir.x * d, 30.0 * S, wc.z + dir.z * d)):
					span += 2
				d += 2.0
			best_span = maxi(best_span, span)
		check(best_span >= 40 * S, "wall has wide solid span at y=30 x S (%d m)" % best_span)
		check(g.is_solid_lod(Vector3(wc.x, 30.0 * S, wc.z), 2.0) and g.is_solid_lod(Vector3(wc.x, 30.0 * S, wc.z), 4.0), "wall visible in far LOD")

	# Ships: solid hull near y=4, open air above midship deck at roof-1, solid in far LOD.
	for sh: Dictionary in ships:
		var shb: AABB = sh.aabb
		var shc: Vector3 = sh.center
		check(g.is_solid(Vector3(shc.x, 4.0 * S, shc.z)), "ship hull solid near y=4 x S")
		check(not g.is_solid(Vector3(shc.x, shb.end.y - 1.0, shc.z)), "ship has open deck above midship")
		check(g.is_solid_lod(Vector3(shc.x, 4.0 * S, shc.z), 2.0), "ship visible in far LOD")


func _check_scatter(pois: Array) -> void:
	var missing_props := 0
	for p: Dictionary in pois:
		if int(p.get("prop_count", 0)) < int(40 * S * S * 0.5):
			missing_props += 1
	check(missing_props == 0, "every POI has PEAK-density props, >= 40 x S^2 / 2 (%d missing)" % missing_props)

	var ring_blocked := 0
	for i in 16:
		var ang := i * TAU / 16.0
		for r: float in [12.0, 16.0]:
			if g.is_solid(Vector3(cos(ang) * r, 3.0, sin(ang) * r)):
				ring_blocked += 1
	check(ring_blocked == 0, "starter foundation water ring is clear of props (%d blocked)" % ring_blocked)

	for kind: StringName in [&"player", &"core"]:
		for pt in g.get_spawn_points(kind):
			check(not g.is_solid(pt), "%s spawn clear of props" % kind)


func _check_spawns(spires: Array) -> void:
	check(g.get_spawn_points(&"crate_low").size() >= 6, "crate_low >= 6 (%d)" % g.get_spawn_points(&"crate_low").size())
	check(g.get_spawn_points(&"crate_mid").size() >= 8, "crate_mid >= 8 (%d)" % g.get_spawn_points(&"crate_mid").size())
	check(g.get_spawn_points(&"crate_high").size() >= 6, "crate_high >= 6 (%d)" % g.get_spawn_points(&"crate_high").size())
	check(g.get_spawn_points(&"crate").size() >= 28, "crate >= 28 (%d)" % g.get_spawn_points(&"crate").size())
	for kind: StringName in [&"drum", &"tank", &"slab"]:
		check(g.get_spawn_points(kind).size() >= 6, "%s >= 6 (%d)" % [kind, g.get_spawn_points(kind).size()])
	var bp := g.get_spawn_points(&"backpack")
	check(bp.size() == 1 and g.get_spawn_points(&"core").size() == 1, "one backpack, one core")
	check(g.get_spawn_points(&"player").size() == 4, "four players can start")
	check(g.get_spawn_points(&"nonsense").is_empty(), "unknown spawn kind is empty")

	if bp.size() == 1:
		var p: Vector3 = bp[0]
		var on_any_spire := false
		for spire: Dictionary in spires:
			var sb: AABB = spire.aabb
			if p.x >= sb.position.x - 1.0 and p.x <= sb.end.x + 1.0 \
				and p.z >= sb.position.z - 1.0 and p.z <= sb.end.z + 1.0 \
				and p.y >= sb.end.y - 30.0 * S:
				on_any_spire = true
		check(on_any_spire, "backpack spawns high on beacon spire (%s)" % str(p))

	var bad := 0
	for kind: StringName in [&"crate_low", &"crate_mid", &"crate_high", &"crate", &"drum", &"tank", &"slab", &"backpack", &"core", &"player"]:
		for pt in g.get_spawn_points(kind):
			if g.is_solid(pt) or g.is_solid(pt + Vector3(0, 0.8, 0)) or not g.is_solid(pt - Vector3(0, 1.2, 0)):
				bad += 1
	check(bad == 0, "every spawn point is clear with solid floor below (%d bad)" % bad)

	# Cross-kind spawn separation: crates, drums, tanks, and slabs must not stack on the exact same point.
	var item_kinds: Array[StringName] = [&"crate", &"drum", &"tank", &"slab"]
	var overlap := 0
	for i in item_kinds.size():
		var pts_a := g.get_spawn_points(item_kinds[i])
		for j in range(i + 1, item_kinds.size()):
			var pts_b := g.get_spawn_points(item_kinds[j])
			for pa in pts_a:
				for pb in pts_b:
					if pa.distance_squared_to(pb) < 0.25:
						overlap += 1
	check(overlap == 0, "distinct spawn item kinds do not collide at same point (%d overlaps)" % overlap)


## The spire's roof, from its centre (half way between the sea bed and the roof).
func sp_roof(spire: Dictionary) -> float:
	return spire.center.y * 2.0 + 14.0


## Details keep their size: just outside the shaft, the collar rings still come every 14 m with air between, however
## tall the spire has grown.
func _check_collars(roof: float, sc: Vector3, yaw: float) -> void:
	var at := func(lx: float, y: float, lz: float) -> Vector3: # the spire's own frame to the world
		return Vector3(sc.x + cos(yaw) * lx - sin(yaw) * lz, y, sc.z + sin(yaw) * lx + cos(yaw) * lz)
	var crown := roof - 18.0 * S
	var on := 0
	var off := 0
	var n := 0
	var y := ceilf(10.0 * S / 14.0) * 14.0
	while y < crown - 10.0 * S:
		var r := (6.8 - 2.2 * clampf((y + 14.0) / (crown + 14.0), 0.0, 1.0)) * S + 0.75
		if g.is_solid(at.call(r, y, r * 0.5)):
			on += 1
		if not g.is_solid(at.call(r, y + 7.0, r * 0.5)):
			off += 1
		n += 1
		y += 14.0
	# Detail props keep their size, so at WORLD_SCALE 1.5 their outcrops cover a few gap samples; the collar rhythm still shows in most rings.
	check(n >= 10 and on >= n * 0.7 and off >= n * 0.6, "spire collars keep their 14 m rhythm (%d rings: %d solid, %d gaps clear)" % [n, on, off])
