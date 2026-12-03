# tests/run.sh city
# The archipelago city generator: POI counts, open-water clearances, BotW sightlines, determinism.
extends TestLib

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
		var massifs := _by_kind(pois, &"ruin_massif")

		check(islands.size() >= 3 and islands.size() <= 4, "3-4 islands (%d)" % islands.size())
		check(ships.size() >= 2 and ships.size() <= 3, "2-3 ships (%d)" % ships.size())
		check(walls.size() == 2, "2 huge walls (%d)" % walls.size())
		check(floats.size() >= 3 and floats.size() <= 4, "3-4 floating islands (%d)" % floats.size())
		check(spires.size() == 1, "1 beacon spire (%d)" % spires.size())
		check(ruins.size() >= 2 and ruins.size() <= 3, "2-3 ruin clusters (%d)" % ruins.size())
		check(massifs.size() >= 3 and massifs.size() <= 4, "3-4 ruin massifs (%d)" % massifs.size())

		_check_clearances(pois)
		_check_sightlines(pois, islands, ships, walls, floats, spires[0], ruins, massifs)
		_check_poi_geometry(islands, ships, walls, floats, spires[0], ruins, massifs)
		_check_scatter(pois)
		_check_spawns(spires[0])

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
				if _box_gap_3d(a, b) < 19.5:
					bad_float_gap += 1
			else:
				if _box_gap_2d(a, b) < 27.5:
					bad_sea_gap += 1
	check(bad_bounds == 0, "all POI bounds finite and non-zero (%d bad)" % bad_bounds)
	check(bad_center == 0, "no POI invades foundation clear zone (%d bad)" % bad_center)
	check(bad_sea_gap == 0, "sea-level POIs have >= 28 m water gap (%d bad)" % bad_sea_gap)
	check(bad_float_gap == 0, "floating islands have >= 20 m 3D clearance (%d bad)" % bad_float_gap)


func _clear(a: Vector3, b: Vector3) -> bool:
	var n := maxi(2, int(a.distance_to(b)))
	for i in range(1, n):
		if g.is_solid(a.lerp(b, float(i) / n)):
			return false
	return true


func _top_corners(box: AABB, up: float) -> Array[Vector3]:
	var y := box.end.y + up
	var mid := box.get_center()
	return [
		Vector3(mid.x, y, mid.z),
		Vector3(box.position.x, y, box.position.z),
		Vector3(box.end.x, y, box.position.z),
		Vector3(box.position.x, y, box.end.z),
		Vector3(box.end.x, y, box.end.z),
	]


func _shows(from: Vector3, box: AABB) -> bool:
	return _top_corners(box, 1.0).any(func(c: Vector3) -> bool: return _clear(from, c))


func _check_sightlines(_pois: Array, islands: Array, ships: Array, walls: Array, floats: Array, spire: Dictionary, ruins: Array, massifs: Array) -> void:
	var eye := Vector3(0, 3.7, 0)
	var non_massif: Array = islands + ships + walls + floats + ruins + [spire]
	var seen_non_massif := 0
	var occluded_non_massif: Array = []
	var visible_islands: Array = []
	var occluded_islands := 0
	var occluded_ships := 0

	for p: Dictionary in non_massif:
		if _shows(eye, p.aabb):
			seen_non_massif += 1
			if p.kind == &"island":
				visible_islands.append(p)
		else:
			occluded_non_massif.append(p)
			if p.kind == &"island":
				occluded_islands += 1
			elif p.kind == &"ship":
				occluded_ships += 1

	check(_shows(eye, spire.aabb), "foundation sees beacon spire")
	check(visible_islands.size() >= 1, "foundation sees >= 1 early island (%d)" % visible_islands.size())
	check(seen_non_massif <= 5, "foundation sees <= 5 non-massif POIs (%d)" % seen_non_massif)
	check(occluded_non_massif.size() * 2 >= non_massif.size(),
		"foundation has >= 50%% non-massif POIs occluded (%d/%d)" % [occluded_non_massif.size(), non_massif.size()])
	check(occluded_ships >= 1 and occluded_islands >= 1,
		"at least 1 ship (%d) and 1 island (%d) occluded from foundation" % [occluded_ships, occluded_islands])

	# Reveal check: each massif peak reveals >= 1 previously occluded POI, and >= 2 distinct in aggregate.
	var revealed_ids := {}
	for m: Dictionary in massifs:
		var mb: AABB = m.aabb
		var peak := Vector3(m.center.x, mb.end.y + 1.7, m.center.z)
		var m_rev := 0
		for idx in occluded_non_massif.size():
			var occ: Dictionary = occluded_non_massif[idx]
			if _shows(peak, occ.aabb):
				m_rev += 1
				revealed_ids[idx] = true
		check(m_rev >= 1, "massif peak reveals >= 1 occluded POI (%d)" % m_rev)
	for isl: Dictionary in visible_islands:
		var ib: AABB = isl.aabb
		var top := Vector3(isl.center.x, ib.end.y + 1.7, isl.center.z)
		for idx in occluded_non_massif.size():
			var occ: Dictionary = occluded_non_massif[idx]
			if _shows(top, occ.aabb):
				revealed_ids[idx] = true
	check(revealed_ids.size() >= 2, "climbing/moving reveals >= 2 distinct occluded POIs (%d)" % revealed_ids.size())

	for p: Dictionary in islands + ships:
		var eyes := _top_corners(p.aabb, 1.7)
		check(eyes.any(func(e: Vector3) -> bool: return _shows(e, spire.aabb)), "%s sees beacon spire" % p.kind)


func _check_poi_geometry(islands: Array, ships: Array, walls: Array, floats: Array, spire: Dictionary, ruins: Array, massifs: Array) -> void:
	# Islands, ruin clusters, and ruin massifs have solid (non-hollow) interiors; massifs have a stepped triangular profile.
	for r: Dictionary in ruins:
		var c: Vector3 = r.center
		check(g.is_solid(Vector3(c.x, 8.0, c.z)), "ruin cluster core is solid")
	for m: Dictionary in massifs:
		var mb: AABB = m.aabb
		var mc: Vector3 = m.center
		check(g.is_solid(Vector3(mc.x, 16.0, mc.z)), "ruin massif central core is solid")
		check(g.is_solid_lod(Vector3(mc.x, 16.0, mc.z), 2.0) and g.is_solid_lod(Vector3(mc.x, 16.0, mc.z), 4.0),
			"ruin massif visible in far LOD")
		var air_corners := 0
		for pt: Vector3 in [
			Vector3(mb.position.x + 1.0, mb.end.y - 2.0, mb.position.z + 1.0),
			Vector3(mb.end.x - 1.0, mb.end.y - 2.0, mb.position.z + 1.0),
			Vector3(mb.position.x + 1.0, mb.end.y - 2.0, mb.end.z - 1.0),
			Vector3(mb.end.x - 1.0, mb.end.y - 2.0, mb.end.z - 1.0),
		]:
			if not g.is_solid(pt):
				air_corners += 1
		check(air_corners >= 2, "ruin massif has stepped triangular upper profile (%d/4 air corners)" % air_corners)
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

	# Beacon Spire: solid shaft at y=20, 60, crown, tapered air at top corners, solid in far LOD.
	var sb: AABB = spire.aabb
	var sc: Vector3 = spire.center
	check(g.is_solid(Vector3(sc.x, 20.0, sc.z)), "spire solid at y=20")
	check(g.is_solid(Vector3(sc.x, 60.0, sc.z)), "spire solid at y=60")
	check(g.is_solid(Vector3(sc.x, sb.end.y - 20.0, sc.z)), "spire solid near crown")
	check(not g.is_solid(Vector3(sb.position.x + 1.0, sb.end.y - 2.0, sb.position.z + 1.0)), "spire tapers above crown")
	check(g.is_solid_lod(Vector3(sc.x, 60.0, sc.z), 2.0) and g.is_solid_lod(Vector3(sc.x, 60.0, sc.z), 4.0), "spire visible in far LOD")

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
				if g.is_solid(Vector3(wc.x + dir.x * d, 30.0, wc.z + dir.z * d)):
					span += 2
				d += 2.0
			best_span = maxi(best_span, span)
		check(best_span >= 40, "wall has wide solid span at y=30 (%d m)" % best_span)
		check(g.is_solid_lod(Vector3(wc.x, 30.0, wc.z), 2.0) and g.is_solid_lod(Vector3(wc.x, 30.0, wc.z), 4.0), "wall visible in far LOD")

	# Ships: solid hull near y=4, open air above midship deck at roof-1, solid in far LOD.
	for sh: Dictionary in ships:
		var shb: AABB = sh.aabb
		var shc: Vector3 = sh.center
		check(g.is_solid(Vector3(shc.x, 4.0, shc.z)), "ship hull solid near y=4")
		check(not g.is_solid(Vector3(shc.x, shb.end.y - 1.0, shc.z)), "ship has open deck above midship")
		check(g.is_solid_lod(Vector3(shc.x, 4.0, shc.z), 2.0), "ship visible in far LOD")


func _check_scatter(pois: Array) -> void:
	var missing_props := 0
	for p: Dictionary in pois:
		if int(p.get("prop_count", 0)) < 40:
			missing_props += 1
	check(missing_props == 0, "every POI has >= 40 PEAK scattered props (%d missing)" % missing_props)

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


func _check_spawns(spire: Dictionary) -> void:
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
		var sb: AABB = spire.aabb
		var p: Vector3 = bp[0]
		var on_spire := p.x >= sb.position.x - 1.0 and p.x <= sb.end.x + 1.0 \
			and p.z >= sb.position.z - 1.0 and p.z <= sb.end.z + 1.0 \
			and p.y >= sb.end.y - 30.0
		check(on_spire, "backpack spawns high on beacon spire (%s)" % str(p))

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
