class_name Landmarks
extends Loot
## Where a seed's live landmarks stand: a boiler on every ship, a cryo-vault on every seawall, a lightning mast on the
## Beacon Spire and driftwood embers on one island in three. Like Loot, each appears only once its ground is loaded.

signal laid


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	laid.emit()


## The layout for a city: [{kind: &"boiler" | &"cryo" | &"mast" | &"embers", at: Vector3}], `at` the core's centre.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var shafts := {} ## poi_index -> Steam Shaft boiler anchor position
	for a_v in g.get_challenge_anchors():
		var a: Dictionary = a_v
		if StringName(a.get("kind", &"")) == &"steam_shaft":
			shafts[int(a.get("poi_index", -1))] = a.get("pos", Vector3.ZERO)
	var out: Array[Dictionary] = []
	for e in pick(g.get_pois()):
		var at: Vector3 = _stand(g, e.aabb)
		var idx := int(e.get("poi_index", -1))
		if StringName(e.kind) == &"boiler" and shafts.has(idx):
			var shaft: Vector3 = shafts[idx]
			at = shaft + Vector3.UP * Landmark.CORE
		out.append({"kind": e.kind, "at": at})
	return out


## Which place gets what: [{kind, aabb, poi_index}]. A kind with no place of its own goes on the nearest place left over.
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
			out.append({"kind": kind, "aabb": p.aabb, "poi_index": int(p.poi_index)})
	for kind: StringName in [&"boiler", &"cryo", &"mast"]:
		if not spare.is_empty() and not out.any(func(e: Dictionary) -> bool: return e.kind == kind):
			var p: Dictionary = spare.pop_front()
			out.append({"kind": kind, "aabb": p.aabb, "poi_index": int(p.poi_index)})
	return out


## How far a place is from the middle of the city.
static func _out(poi: Dictionary) -> float:
	var c: Vector3 = (poi.aabb as AABB).get_center()
	return Vector2(c.x, c.z).length()


## A core's centre resting on the highest solid above the water at the middle of `box`, or in rings round the middle.
static func _stand(g: CityTerrainGenerator, box: AABB) -> Vector3:
	var mid := box.get_center()
	for ring in 6:
		for k in (8 if ring > 0 else 1):
			var at := Vector3(mid.x, box.end.y, mid.z) + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * ring * 2.0
			while at.y > 1.0:
				if g.is_solid(at):
					return at + Vector3.UP * Landmark.CORE
				at.y -= 0.5
	return Vector3(mid.x, box.end.y, mid.z) # ponytail: nothing solid within 10 m of the middle: hangs at the top


## The nearest live landmark within `reach` of `point`, or null.
func source_at(point: Vector3, reach: float) -> Landmark:
	var best: Landmark = null
	for child in get_children():
		if not (child is Landmark):
			continue
		var l := child as Landmark
		var d := l.global_position.distance_to(point)
		if d <= reach and l.alive:
			best = l
			reach = d
	return best


func _spawn(e: Dictionary) -> void:
	var l := Landmark.new()
	l.city = city
	l.kind = e.kind
	l.position = e.at
	add_child(l)


func _process(dt: float) -> void:
	super._process(dt)
