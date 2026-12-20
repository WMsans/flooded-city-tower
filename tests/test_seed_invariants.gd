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


func _run() -> void:
	var fails := {
		"island_count": [], "ship_count": [], "ruin_count": [], "wall_count": [],
		"float_count": [], "spire_count": [], "float_top": [], "spire_top": [],
		"landmark": [], "capacity": [], "bay": [], "near": [],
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

		var kinds := Landmarks.pick(pois).map(func(e: Dictionary) -> StringName: return e.kind)
		for need: StringName in [&"boiler", &"cryo", &"mast"]:
			if not kinds.has(need):
				fails["landmark"].append("seed %d missing %s" % [s, need])

		var cap := g.get_spawn_points(&"crate_low").size() \
			+ 2 * g.get_spawn_points(&"crate_mid").size() \
			+ 3 * g.get_spawn_points(&"crate_high").size()
		if cap < RELIC_CAPACITY:
			fails["capacity"].append("seed %d: %d" % [s, cap])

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
