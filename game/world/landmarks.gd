class_name Landmarks
extends Loot
## Where a seed's live landmarks stand: a boiler on every ship, a cryo-vault on every seawall, a lightning mast on the
## Beacon Spire and driftwood embers on one island in three. Like Loot, each appears only once its ground is loaded.

const SMOKE_RANGE := 550.0
const SMOKE_HEIGHT := 40.0
const PLUME_CHECK := 0.5
const SMOKE_COLOR := Color(0.14, 0.14, 0.16, 0.55)
const SMOKE_PUFFS := 9

var _plume_root: Node3D
var _plumes: Array[Dictionary] = [] ## [{node, at}] active Freighter smoke plumes
var _plume_clock := 0.0
var _smoke_time := 0.0


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	_clear_plumes()
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	_ensure_plume_root()
	for e: Dictionary in plan:
		if e.kind != &"boiler":
			continue
		var at: Vector3 = e.at
		var plume := _make_plume()
		plume.position = at + Vector3.UP * 1.5
		_plume_root.add_child(plume)
		_plumes.append({"node": plume, "at": at})


func _ensure_plume_root() -> void:
	if _plume_root == null or not is_instance_valid(_plume_root):
		_plume_root = Node3D.new()
		_plume_root.name = &"Plumes"
		add_child(_plume_root)


func _clear_plumes() -> void:
	if _plume_root != null and is_instance_valid(_plume_root):
		for child in _plume_root.get_children():
			child.free()
	_plumes.clear()


## A natural dark smoke column: low-poly puffs tapering in alpha up to SMOKE_HEIGHT, visible out to SMOKE_RANGE.
func _make_plume() -> Node3D:
	var plume := Node3D.new()
	plume.name = &"SmokePlume"
	for i in SMOKE_PUFFS:
		var t := float(i) / float(SMOKE_PUFFS - 1)
		var puff := MeshInstance3D.new()
		puff.name = &"Puff%d" % i
		var sphere := SphereMesh.new()
		sphere.radius = lerpf(0.7, 3.6, t)
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 6
		sphere.rings = 4
		puff.mesh = sphere
		puff.position.y = t * SMOKE_HEIGHT
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(SMOKE_COLOR.r, SMOKE_COLOR.g, SMOKE_COLOR.b, lerpf(SMOKE_COLOR.a, 0.04, t))
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = false
		puff.material_override = mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visibility_range_end = SMOKE_RANGE
		puff.visibility_range_end_margin = 50.0
		puff.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		plume.add_child(puff)
	return plume


## The layout for a city: [{kind: &"boiler" | &"cryo" | &"mast" | &"embers", at: Vector3}], `at` the core's centre.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in pick(g.get_pois()):
		out.append({"kind": e.kind, "at": _stand(g, e.aabb)})
	return out


## Which place gets what: [{kind, aabb}]. A kind with no place of its own goes on the nearest place left over.
static func pick(pois: Array) -> Array[Dictionary]:
	var near := pois.duplicate() # nearest the middle first: the first spire is the Beacon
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
			out.append({"kind": kind, "aabb": p.aabb})
	for kind: StringName in [&"boiler", &"cryo", &"mast"]:
		if not spare.is_empty() and not out.any(func(e: Dictionary) -> bool: return e.kind == kind):
			out.append({"kind": kind, "aabb": (spare.pop_front() as Dictionary).aabb})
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
	_smoke_time += dt
	_animate_plumes()
	_plume_clock += dt
	if _plume_clock < PLUME_CHECK:
		return
	_plume_clock = 0.0
	if city == null:
		return
	for i in range(_plumes.size() - 1, -1, -1):
		var e: Dictionary = _plumes[i]
		var node: Node3D = e.node
		if not is_instance_valid(node):
			_plumes.remove_at(i)
			continue
		var at: Vector3 = e.at
		if city.flood.level > at.y + Landmark.CORE:
			node.queue_free()
			_plumes.remove_at(i)


func _animate_plumes() -> void:
	for e: Dictionary in _plumes:
		var node: Node3D = e.node
		if not is_instance_valid(node):
			continue
		var count := node.get_child_count()
		for i in count:
			var puff := node.get_child(i) as Node3D
			if puff == null:
				continue
			var t := float(i) / maxf(1.0, float(count - 1))
			var phase := _smoke_time * 0.6 + float(i) * 0.7
			var drift := fmod(_smoke_time * (0.25 + 0.15 * t) + float(i) * 0.35, 1.0) * 0.5
			puff.position = Vector3(
				sin(phase) * (0.25 + 0.9 * t),
				t * SMOKE_HEIGHT + drift,
				cos(phase * 0.7) * (0.2 + 0.6 * t)
			)
