class_name Pickups
extends Loot
## Where a seed's upgrades lie (GDD 6.2): tank chambers, Intake Pressure tiers and nozzles, the better ones at the
## riskier places. Like Loot, each appears only once its ground is loaded.

const NOZZLES: Array[StringName] = [&"wide_coat", &"mortar", &"jet"]


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))


## The layout for a city: [{what: &"chamber" | &"pressure" | &"nozzle", value: Variant, at: Vector3}]. Solo: one set
## for each kind of place, not one for each place.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = g.seed
	var pois := g.get_pois().filter(func(p: Dictionary) -> bool: return p.kind != &"skyline")
	pois.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Landmarks._out(a) < Landmarks._out(b))
	var here: Array = pois.map(func(_p: Dictionary) -> Array: return []) # the spawn points of each place
	for at in g.get_spawn_points(&"crate"): # the low, mid and high ones
		here[_nearest(pois, at)].append(at)
	var spots := {} # {kind: its points, those nearest the middle first}
	var clusters: Array = []
	for i in pois.size():
		if pois[i].kind == &"ruin_cluster":
			clusters.append(here[i])
		else:
			spots.get_or_add(pois[i].kind, []).append_array(here[i])
	var start := Start.find(g) # the islands' are the early ones: those nearest where the run starts come first
	spots.get(&"island", []).sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x - start.x, a.z - start.z).length_squared() < Vector2(b.x - start.x, b.z - start.z).length_squared())

	var mid := 3 + rng.randi() % 2 # ships get one of tiers 3 and 4, seawalls the other
	var rows := {
		&"island": [[&"chamber", null], [&"pressure", 2], [&"nozzle", &"wide_coat"]],
		&"ship": [[&"nozzle", [&"jet", &"mortar"][rng.randi() % 2]], [&"pressure", mid]],
		&"wall": [[&"nozzle", [&"wide_coat", &"mortar"][rng.randi() % 2]], [&"chamber", null], [&"pressure", 7 - mid]],
		&"floating_island": [[&"chamber", null], [&"pressure", 5]],
		&"spire": [[&"pressure", 5], [&"chamber", null]], # and every nozzle no row above has dealt
	}
	if rng.randi() % 3 == 0:
		rows[&"floating_island"].append([&"nozzle", &"jet"])
	var out: Array[Dictionary] = []
	for kind: StringName in rows:
		if kind == &"spire":
			for n in NOZZLES:
				if not out.any(func(e: Dictionary) -> bool: return e.what == &"nozzle" and e.value == n):
					rows[kind].append([&"nozzle", n])
		var free: Array = spots.get(kind, [])
		for item: Array in rows[kind]:
			if not free.is_empty():
				# the islands' go nearest the start, the spire's on the Beacon (the nearest the middle) while it has room
				var i := 0 if kind in [&"island", &"spire"] else rng.randi() % free.size()
				out.append({"what": item[0], "value": item[1], "at": free.pop_at(i)})

	var strays := [[&"chamber", null], [&"pressure", 2], [&"pressure", 3], [&"pressure", 4]]
	strays.append_array(NOZZLES.map(func(n: StringName) -> Array: return [&"nozzle", n]))
	for k in range(0, clusters.size(), 4): # one ruin cluster in four
		if not clusters[k].is_empty():
			var item: Array = strays[rng.randi() % strays.size()]
			out.append({"what": item[0], "value": item[1], "at": clusters[k][rng.randi() % clusters[k].size()]})
	return out


## The index of the place whose box is nearest `at`.
static func _nearest(pois: Array, at: Vector3) -> int:
	var best := 0
	var near := INF
	for i in pois.size():
		var box: AABB = pois[i].aabb
		var d := at.distance_squared_to(at.clamp(box.position, box.end))
		if d < near:
			near = d
			best = i
	return best


func _spawn(e: Dictionary) -> void:
	var p := Pickup.new()
	p.what = e.what
	p.value = e.value
	p.position = e.at
	add_child(p)
