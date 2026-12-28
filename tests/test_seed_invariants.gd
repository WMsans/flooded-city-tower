# tests/run.sh seed_invariants
# Seed guarantees (archipelago-and-pois.md §5): all POI archetypes, floating island and spire altitude bands, live
# landmark sources, enough relic spot capacity, and a clear start bay with an island and a ruin cluster close by.
extends TestLib

const SEEDS := 20
const ISLAND_MIN := 5
const SHIP_MIN := 4
const RUIN_MIN := 4
const WALL_MIN := 3
const FLOAT_MIN := 5
const SPIRE_COUNT := 2
const FLOAT_TOP_LO := 135.0
const FLOAT_TOP_HI := 195.0
const SPIRE_TOP_LO := 215.0
const SPIRE_TOP_HI := 290.0
const BAY_RADIUS := 35.0
const NEAR_POI := 250.0
const RELIC_CAPACITY := 32
const S := 1.5 ## mirrors WORLD_SCALE in city_terrain.cpp


func _run() -> void:
	var fails := {
		"island_count": [], "ship_count": [], "ruin_count": [], "wall_count": [],
		"float_count": [], "spire_count": [], "float_top": [], "spire_top": [],
		"landmark": [], "capacity": [], "bay": [], "near": [],
		"rubber_island": [], "rubber_ship": [], "rubber_high": [], "fuel": [], "glass": [],
		"ped_low": [], "ped_mid": [], "starter_relic": [], "poi_relics": [],
	}
	for s in range(1, SEEDS + 1):
		var g := CityTerrainGenerator.new()
		g.seed = s
		var pois := g.get_pois()
		var count := {&"island": 0, &"ship": 0, &"ruin_cluster": 0, &"wall": 0, &"floating_island": 0, &"spire": 0}
		var near_island := false
		var near_ruin := false
		for p: Dictionary in pois:
			var kind: StringName = p.kind
			if count.has(kind):
				count[kind] += 1
			var c: Vector3 = p.center
			var dist := Vector2(c.x, c.z).length()
			if dist <= NEAR_POI:
				if kind == &"island":
					near_island = true
				elif kind == &"ruin_cluster":
					near_ruin = true
			if kind != &"floating_island" and dist < BAY_RADIUS:
				fails["bay"].append("seed %d %s %.1f m" % [s, kind, dist])
			if kind == &"floating_island" or kind == &"spire":
				var top: float = (p.aabb as AABB).end.y
				if kind == &"floating_island":
					if top < FLOAT_TOP_LO or top > FLOAT_TOP_HI:
						fails["float_top"].append("seed %d %.1f m" % [s, top])
				elif top < SPIRE_TOP_LO or top > SPIRE_TOP_HI:
					fails["spire_top"].append("seed %d %.1f m" % [s, top])
		if count[&"island"] < ISLAND_MIN:
			fails["island_count"].append("seed %d: %d" % [s, count[&"island"]])
		if count[&"ship"] < SHIP_MIN:
			fails["ship_count"].append("seed %d: %d" % [s, count[&"ship"]])
		if count[&"ruin_cluster"] < RUIN_MIN:
			fails["ruin_count"].append("seed %d: %d" % [s, count[&"ruin_cluster"]])
		if count[&"wall"] < WALL_MIN:
			fails["wall_count"].append("seed %d: %d" % [s, count[&"wall"]])
		if count[&"floating_island"] < FLOAT_MIN:
			fails["float_count"].append("seed %d: %d" % [s, count[&"floating_island"]])
		if count[&"spire"] != SPIRE_COUNT:
			fails["spire_count"].append("seed %d: %d" % [s, count[&"spire"]])
		if not near_island or not near_ruin:
			fails["near"].append("seed %d: island %s ruin %s" % [s, near_island, near_ruin])

		var starter := g.get_spawn_points(&"starter_relic")
		if starter.size() != 1:
			fails["starter_relic"].append("seed %d: %d points" % [s, starter.size()])
		var dealt := Pickups.deal(g)
		for poi: Dictionary in pois:
			if poi.kind == &"skyline":
				continue
			var relic_box := (poi.aabb as AABB).grow(2.5)
			var dealt_n := 0
			for e: Dictionary in dealt:
				if relic_box.has_point(e.at):
					dealt_n += 1
			if dealt_n < 1:
				fails["poi_relics"].append("seed %d %s" % [s, poi.kind])

		var kinds := Landmarks.pick(pois).map(func(e: Dictionary) -> StringName: return e.kind)
		for need: StringName in [&"boiler", &"cryo", &"mast"]:
			if not kinds.has(need):
				fails["landmark"].append("seed %d missing %s" % [s, need])

		var cap := g.get_spawn_points(&"crate_low").size() \
			+ 2 * g.get_spawn_points(&"crate_mid").size() \
			+ 3 * g.get_spawn_points(&"crate_high").size()
		if cap < RELIC_CAPACITY:
			fails["capacity"].append("seed %d: %d" % [s, cap])

		var rubber := g.get_feature_points(&"rubber_pocket")
		var islands_rubber := 0
		var ships_rubber := 0
		var ships_fuel := 0
		for p: Dictionary in pois:
			if p.kind == &"island" or p.kind == &"ship":
				var box := (p.aabb as AABB).grow(1.0)
				if _any_in(rubber, box):
					if p.kind == &"island":
						islands_rubber += 1
					else:
						ships_rubber += 1
		for e: Dictionary in Landmarks.deal(g):
			if e.kind == &"boiler":
				var at: Vector3 = e.at
				if Landmark.fuel_spot(g, at, 0.0).is_finite() and Landmark.fuel_spot(g, at, -PI * 0.5).is_finite():
					ships_fuel += 1
		if islands_rubber < 3:
			fails["rubber_island"].append("seed %d: %d" % [s, islands_rubber])
		if ships_rubber < 3:
			fails["rubber_ship"].append("seed %d: %d" % [s, ships_rubber])
		if ships_fuel < 3:
			fails["fuel"].append("seed %d: %d" % [s, ships_fuel])
		var high := g.get_feature_points(&"rubber_high")
		if high.size() < 2:
			fails["rubber_high"].append("seed %d: %d" % [s, high.size()])
		var glass_ok := true
		for p: Dictionary in pois:
			if p.kind == &"spire" and not _spire_has_glass(g, p):
				glass_ok = false
		if not glass_ok:
			fails["glass"].append("seed %d" % s)

		# About one in three relic crate spots sits on a thin 1 m wide Timber or Rubble support column.
		for tier: StringName in [&"crate_low", &"crate_mid"]:
			var pts := g.get_spawn_points(tier)
			var on_ped := 0
			for pt: Vector3 in pts:
				if _on_pedestal(g, pt):
					on_ped += 1
			var key := "ped_low" if tier == &"crate_low" else "ped_mid"
			if pts.is_empty() or on_ped * 4 < pts.size() or on_ped * 2 > pts.size():
				fails[key].append("seed %d: %d/%d" % [s, on_ped, pts.size()])

	check(fails["island_count"].is_empty(), "every seed has >= %d islands (%s)" % [ISLAND_MIN, fails["island_count"]])
	check(fails["ship_count"].is_empty(), "every seed has >= %d ships (%s)" % [SHIP_MIN, fails["ship_count"]])
	check(fails["ruin_count"].is_empty(), "every seed has >= %d ruin clusters (%s)" % [RUIN_MIN, fails["ruin_count"]])
	check(fails["wall_count"].is_empty(), "every seed has >= %d walls (%s)" % [WALL_MIN, fails["wall_count"]])
	check(fails["float_count"].is_empty(), "every seed has >= %d floating islands (%s)" % [FLOAT_MIN, fails["float_count"]])
	check(fails["spire_count"].is_empty(), "every seed has %d spires (%s)" % [SPIRE_COUNT, fails["spire_count"]])
	check(fails["float_top"].is_empty(), "floating island tops in %d..%d m (%s)" % [FLOAT_TOP_LO, FLOAT_TOP_HI, fails["float_top"]])
	check(fails["spire_top"].is_empty(), "spire tops in %d..%d m (%s)" % [SPIRE_TOP_LO, SPIRE_TOP_HI, fails["spire_top"]])
	check(fails["landmark"].is_empty(), "every seed has a boiler, a cryo and a mast (%s)" % [fails["landmark"]])
	check(fails["capacity"].is_empty(), "relic capacity low + 2*mid + 3*high >= %d (%s)" % [RELIC_CAPACITY, fails["capacity"]])
	check(fails["bay"].is_empty(), "sea-level POIs stay out of the %d m start bay (%s)" % [BAY_RADIUS, fails["bay"]])
	check(fails["near"].is_empty(), "every seed has an island and a ruin cluster within %d m (%s)" % [NEAR_POI, fails["near"]])
	check(fails["rubber_island"].is_empty(), "rubber pockets on >= 3 islands (%s)" % [fails["rubber_island"]])
	check(fails["rubber_ship"].is_empty(), "rubber pockets on >= 3 ships (%s)" % [fails["rubber_ship"]])
	check(fails["fuel"].is_empty(), "fuel drums on >= 3 ships (%s)" % [fails["fuel"]])
	check(fails["rubber_high"].is_empty(), "high rubber caches >= 2 (%s)" % [fails["rubber_high"]])
	check(fails["glass"].is_empty(), "spire facade voxels include Glass (%s)" % [fails["glass"]])
	check(fails["ped_low"].is_empty(), "crate_low spots on thin Timber/Rubble pedestals, about one in three (%s)" % [fails["ped_low"]])
	check(fails["ped_mid"].is_empty(), "crate_mid spots on thin Timber/Rubble pedestals, about one in three (%s)" % [fails["ped_mid"]])
	check(fails["starter_relic"].is_empty(), "every seed has a starter_relic spawn point (%s)" % [fails["starter_relic"]])
	check(fails["poi_relics"].is_empty(), "every non-skyline POI gets >= 1 dealt relic (%s)" % [fails["poi_relics"]])


## Whether `pt` stands on a thin 1 m Timber or Rubble support column.
static func _on_pedestal(g: CityTerrainGenerator, pt: Vector3) -> bool:
	var under := pt - Vector3(0, 1.2, 0)
	var mat := g.get_material(under)
	if mat != Mat.TIMBER and mat != Mat.RUBBLE:
		return false
	var probe := pt - Vector3(0, 1.4, 0)
	if not g.is_solid(probe):
		return false
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if g.is_solid(probe + d * 0.85):
			return false
	return true


static func _any_in(pts: PackedVector3Array, box: AABB) -> bool:
	for pt: Vector3 in pts:
		if box.has_point(pt):
			return true
	return false


## Samples the shaft's four faces between collars for a pane of Glass.
static func _spire_has_glass(g: CityTerrainGenerator, spire: Dictionary) -> bool:
	if not g.has_method(&"get_material"):
		return false
	var c: Vector3 = spire.center
	var yaw: float = spire.yaw
	var crown := c.y * 2.0 + 14.0 - 18.0 * S
	for k in range(1, 16):
		var y := 14.0 * k + 8.0
		if y > crown - 2.0:
			break
		var r := (6.8 - 2.2 * clampf((y + 14.0) / (crown + 14.0), 0.0, 1.0)) * S
		for face in 4:
			for off: float in [-3.2, -2.4, 0.0, 2.4, 3.2]:
				var lx := 0.0
				var lz := 0.0
				match face:
					0: lx = r + 0.12; lz = off
					1: lx = -(r + 0.12); lz = off
					2: lx = off; lz = r + 0.12
					3: lx = off; lz = -(r + 0.12)
				var pt := Vector3(c.x + cos(yaw) * lx - sin(yaw) * lz, y, c.z + sin(yaw) * lx + cos(yaw) * lz)
				if g.call(&"get_material", pt, 0.5) == Mat.GLASS:
					return true
	return false
