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

		check(islands.size() >= 3 and islands.size() <= 4, "3-4 islands (%d)" % islands.size())
		check(ships.size() >= 2 and ships.size() <= 3, "2-3 ships (%d)" % ships.size())
		check(walls.size() == 2, "2 huge walls (%d)" % walls.size())
		check(floats.size() >= 3 and floats.size() <= 4, "3-4 floating islands (%d)" % floats.size())
		check(spires.size() == 1, "1 beacon spire (%d)" % spires.size())
		check(ruins.size() >= 2 and ruins.size() <= 3, "2-3 ruin clusters (%d)" % ruins.size())

		_check_clearances(pois)
		_check_sightlines(pois, islands, ships, walls, floats, spires[0])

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


func _check_sightlines(_pois: Array, islands: Array, ships: Array, walls: Array, floats: Array, spire: Dictionary) -> void:
	var eye := Vector3(0, 3.7, 0)
	var seen_islands := islands.filter(func(p: Dictionary) -> bool: return _shows(eye, p.aabb)).size()
	var seen_ships := ships.filter(func(p: Dictionary) -> bool: return _shows(eye, p.aabb)).size()
	var seen_walls := walls.filter(func(p: Dictionary) -> bool: return _shows(eye, p.aabb)).size()
	var seen_floats := floats.filter(func(p: Dictionary) -> bool: return _shows(eye, p.aabb)).size()
	check(seen_islands >= 2, "foundation sees >= 2 islands (%d)" % seen_islands)
	check(seen_ships >= 1, "foundation sees >= 1 ship (%d)" % seen_ships)
	check(seen_walls >= 1, "foundation sees >= 1 wall (%d)" % seen_walls)
	check(seen_floats >= 1, "foundation sees >= 1 floating island (%d)" % seen_floats)
	check(_shows(eye, spire.aabb), "foundation sees beacon spire")

	for p: Dictionary in islands + ships:
		var eyes := _top_corners(p.aabb, 1.7)
		check(eyes.any(func(e: Vector3) -> bool: return _clear(e, eye)), "%s sees foundation" % p.kind)
		check(eyes.any(func(e: Vector3) -> bool: return _shows(e, spire.aabb)), "%s sees beacon spire" % p.kind)
