# tests/run.sh city
# The city generator from Godot: what every seed must hold, and the sightlines, against the solids themselves.
extends TestLib

const KINDS: Array[StringName] = [&"crate", &"drum", &"tank", &"slab"]
const SEEDS: Array[int] = [-1, 0, 7, 2147483648, 12345, 99, 4, 31337]

var g: CityTerrainGenerator


func _run() -> void:
	for s in SEEDS:
		g = CityTerrainGenerator.new()
		g.seed = s
		print("seed %d" % s)
		var cluster_towers := g.get_towers().filter(func(t: Dictionary) -> bool: return t.cluster >= 0)
		check(cluster_towers.size() >= 12 and cluster_towers.size() <= 18, "12-18 cluster towers (%d)" % cluster_towers.size())
		for kind in KINDS:
			check(g.get_spawn_points(kind).size() >= 6, "%s points (%d)" % [kind, g.get_spawn_points(kind).size()])
		check(g.get_spawn_points(&"crate").size() >= 28, "crates for every device twice")
		check(g.get_spawn_points(&"backpack").size() == 1 and g.get_spawn_points(&"core").size() == 1, "one backpack, one core")
		check(g.get_spawn_points(&"player").size() == 4, "four players can start")
		check(g.get_spawn_points(&"nonsense").is_empty(), "an unknown kind has no points")
		var bad := 0
		for kind: StringName in KINDS + ([&"backpack", &"core", &"player"] as Array[StringName]):
			for p in g.get_spawn_points(kind):
				if g.is_solid(p) or not g.is_solid(p - Vector3(0, 1.2, 0)):
					bad += 1
		check(bad == 0, "every point is clear and has a floor (%d bad)" % bad)
		_sightlines(cluster_towers)
		_entries(cluster_towers)
		_wear(cluster_towers)
	var a := CityTerrainGenerator.new()
	var b := CityTerrainGenerator.new()
	a.seed = 5
	b.seed = 6
	check(a.get_towers() != b.get_towers(), "two seeds are two cities")
	b.seed = 5
	check(a.get_towers() == b.get_towers(), "one seed is one city")


func _clear(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b))
	for i in range(1, n):
		if g.is_solid(a.lerp(b, float(i) / n)):
			return false
	return true


func _corners(box: AABB, up: float) -> Array[Vector3]:
	var y := box.end.y + up
	return [Vector3(box.position.x, y, box.position.z), Vector3(box.end.x, y, box.position.z),
		Vector3(box.position.x, y, box.end.z), Vector3(box.end.x, y, box.end.z)]


func _shows(from: Vector3, box: AABB) -> bool:
	return _corners(box, 0.5).any(func(c: Vector3) -> bool: return _clear(from, c))


func _sightlines(towers: Array) -> void:
	var eye := Vector3(0, 3.7, 0)
	var landmark: AABB = g.get_towers().filter(func(t: Dictionary) -> bool: return t.kind == &"landmark")[0].aabb
	for c in 3:
		var mine := towers.filter(func(t: Dictionary) -> bool: return t.cluster == c)
		var others := towers.filter(func(t: Dictionary) -> bool: return t.cluster != c)
		check(mine.any(func(t: Dictionary) -> bool: return _shows(eye, t.aabb)), "cluster %d shows from the foundation" % c)
		var top: Dictionary = mine.reduce(func(m: Dictionary, t: Dictionary) -> Dictionary: return t if t.aabb.end.y > m.aabb.end.y else m)
		var eyes := _corners(top.aabb, 1.7)
		check(eyes.any(func(e: Vector3) -> bool: return _shows(e, landmark)), "its tallest roof sees the landmark")
		check(eyes.any(func(e: Vector3) -> bool: return _clear(e, eye)), "and the foundation")
		check(eyes.any(func(e: Vector3) -> bool: return others.any(func(t: Dictionary) -> bool: return _shows(e, t.aabb))), "and another cluster")


## A way in through the waterline on every face.
func _entries(towers: Array) -> void:
	var shut := 0
	for t: Dictionary in towers:
		var b: AABB = t.aabb
		var mid := b.get_center()
		for p: Vector3 in [Vector3(b.position.x + 0.5, 2, mid.z), Vector3(b.end.x - 0.5, 2, mid.z),
				Vector3(mid.x, 2, b.position.z + 0.5), Vector3(mid.x, 2, b.end.z - 0.5)]:
			if g.is_solid(p):
				shut += 1
	check(shut == 0, "every face has a way in at the waterline (%d shut)" % shut)


## How much of the shell is gone, windows aside: sampled in the concrete bands just over the slabs.
func _wear(towers: Array) -> void:
	var gone := 0
	var all := 0
	for t: Dictionary in towers:
		var b: AABB = t.aabb
		var y := 7.75 # over the windows, under the slab
		while y < b.end.y - 2.0:
			var x := b.position.x + 1.25
			while x < b.end.x - 1.0:
				all += 1
				gone += 0 if g.is_solid(Vector3(x, y, b.position.z + 0.5)) else 1
				x += 1.0
			y += 4.0
	var share := float(gone) / all
	check(share > 0.10 and share < 0.25, "10-25%% of the shell is broken away (%.0f%%)" % (share * 100.0))
