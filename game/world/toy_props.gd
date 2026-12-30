class_name ToyProps
extends Loot
## Stages the five elemental toy props in combo sightlines at challenge anchors and POI approaches, keeps lightweight
## distant proxies out to 85 m, and owns the Spire's live cage charge emitter + loose steel chunks.

const SCENES := {
	&"brazier": preload("res://game/world/toys/blazing_brazier.tscn"),
	&"fuel_drum": preload("res://game/world/toys/fuel_drum_toy.tscn"),
	&"rubber_pad": preload("res://game/world/toys/rubber_bumper_toy.tscn"),
	&"cryo_tank": preload("res://game/world/toys/cryo_tank_toy.tscn"),
	&"spark_box": preload("res://game/world/toys/spark_box_toy.tscn"),
}
const PROXY_RANGE := 85.0
const PROXY_MARGIN := 15.0
const MIN_SPACING := 2.2

var _proxies := {} ## int plan index -> Node3D distant toy proxy
var _bodies: Array[Node] = [] ## persistent loose steel chunks spawned for the Magnetic Heist
var _proxy_root: Node3D
var _proxy_clock := 0.0


## Live charge emitter covering the Spire electric cage floor and bars.
class CageCharge extends Node3D:
	const HALF := Vector3(2.2, 1.7, 2.2)
	const EVERY := 0.5
	const LIFETIME := 1.2
	const RATE := 20.0

	var city: CityWorld
	var yaw := 0.0
	var _clock := 0.0
	var _arc: GPUParticles3D


	func _ready() -> void:
		_arc = GPUParticles3D.new()
		_arc.amount = 24
		_arc.lifetime = 0.35
		_arc.visibility_range_end = 70.0
		_arc.position = Vector3(0.0, 1.7, 0.0)
		var proc := ParticleProcessMaterial.new()
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		proc.emission_sphere_radius = 1.9
		proc.direction = Vector3(0, 1, 0)
		proc.spread = 180.0
		proc.initial_velocity_min = 0.4
		proc.initial_velocity_max = 1.4
		proc.gravity = Vector3.ZERO
		_arc.process_material = proc
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 0.8
		mat.metallic = 0.0
		mat.albedo_color = Color(0.55, 0.82, 1.0, 0.95)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		var quad := QuadMesh.new()
		quad.material = mat
		quad.size = Vector2(0.07, 0.07)
		_arc.draw_pass_1 = quad
		add_child(_arc)
		_stamp()


	func _stamp() -> void:
		if city == null or not is_instance_valid(city.world):
			return
		city.world.add_element_box(Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.67),
			HALF, {"charge": 1.0, "wetness": 0.8}, LIFETIME, RATE)


	func _physics_process(dt: float) -> void:
		_clock -= dt
		if _clock > 0.0:
			return
		_clock = EVERY
		_stamp()


func _ready() -> void:
	pass # the city lays these out, once its seed is set


func lay() -> void:
	_ensure_proxy_root()
	for child in _proxy_root.get_children():
		child.free()
	for child in get_children():
		if child != _proxy_root:
			child.free()
	for b in _bodies:
		if is_instance_valid(b):
			b.queue_free()
	_bodies.clear()
	_proxies.clear()
	spawned = 0
	plan = deal(city.generator)
	_waiting.assign(range(plan.size()))
	for i in plan.size():
		var e: Dictionary = plan[i]
		e["idx"] = i
		plan[i] = e
		var kind: StringName = e.kind
		if not SCENES.has(kind):
			continue
		var proxy := (SCENES[kind] as PackedScene).instantiate() as ToyProp
		_configure(proxy, e)
		proxy.setup(city, e.get("approach", Vector3.FORWARD), true)
		_set_visibility_range(proxy)
		_proxy_root.add_child(proxy)
		_proxies[i] = proxy


func _ensure_proxy_root() -> void:
	if _proxy_root == null or not is_instance_valid(_proxy_root):
		_proxy_root = Node3D.new()
		_proxy_root.name = &"Proxies"
		add_child(_proxy_root)


static func _configure(prop: ToyProp, e: Dictionary) -> void:
	prop.position = e.at
	if prop is RubberBumperToy:
		(prop as RubberBumperToy).tilt_deg = float(e.get("tilt_deg", 0.0))


func _set_visibility_range(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			gi.visibility_range_end = PROXY_RANGE
			gi.visibility_range_end_margin = PROXY_MARGIN
		for c in n.get_children():
			stack.append(c)


## The layout for a city: [{kind, at, approach, tilt_deg?}]. Per-anchor staged toy sets plus 2 approach toys for
## each Island, Ruin Cluster, Ship, and Seawall.
static func deal(g: CityTerrainGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var placed: Array[Vector3] = []
	var anchors: Array = g.get_challenge_anchors()
	var pois: Array = g.get_pois()
	var anchor_by_poi := {}
	for a_v in anchors:
		var a: Dictionary = a_v
		var pos: Vector3 = a.get("pos", Vector3.ZERO)
		var app := _flat_dir(a.get("approach", Vector3.ZERO), Vector3.FORWARD)
		var side := Vector3(-app.z, 0.0, app.x)
		var kind: StringName = a.get("kind", &"")
		var poi_index := int(a.get("poi_index", -1))
		if poi_index >= 0 and not anchor_by_poi.has(poi_index):
			anchor_by_poi[poi_index] = {"pos": pos, "approach": app}
		match kind:
			&"showcase_bay":
				_add_toy(out, placed, g, &"brazier", pos, app, 0.8, 2.0, -app)
				_add_toy(out, placed, g, &"rubber_pad", pos, -app, 2.2, 3.6, -app, 30.0)
				_add_toy(out, placed, g, &"fuel_drum", pos, side, 2.2, 4.2, side)
			&"crane":
				_add_toy(out, placed, g, &"brazier", pos, side, 2.4, 4.0, -side)
				_add_toy(out, placed, g, &"rubber_pad", pos, app, 2.2, 4.0, -app, 30.0)
			&"sea_cave":
				_add_toy(out, placed, g, &"fuel_drum", pos, app, 2.0, 3.6, -app)
				_add_toy(out, placed, g, &"spark_box", pos, side, 2.4, 4.0, -side)
			&"vault":
				_add_toy(out, placed, g, &"fuel_drum", pos, app, 2.0, 4.0, -app)
				_add_toy(out, placed, g, &"spark_box", pos, side, 2.4, 4.5, -side)
				_add_toy(out, placed, g, &"cryo_tank", pos, -side, 2.4, 4.5, side)
			&"chasm":
				_add_toy(out, placed, g, &"rubber_pad", pos, -app, 0.8, 2.0, app, 30.0)
				_add_toy(out, placed, g, &"spark_box", pos, side, 2.2, 3.6, -side)
			&"steam_shaft":
				_add_toy(out, placed, g, &"rubber_pad", pos, side, 2.5, 4.5, -side)
			&"cargo_hold":
				_add_toy(out, placed, g, &"fuel_drum", pos, side, 1.2, 2.4, -side)
				_add_toy(out, placed, g, &"spark_box", pos, -side, 2.4, 3.8, side)
			&"ice_lock":
				_add_toy(out, placed, g, &"brazier", pos, app, 7.5, 11.5, app)
				_add_toy(out, placed, g, &"fuel_drum", pos, app, 2.0, 3.6, -app)
			&"wall_tunnel":
				_add_toy(out, placed, g, &"brazier", pos, app, 2.0, 4.0, app)
				_add_toy(out, placed, g, &"fuel_drum", pos, side, 2.2, 4.0, -side)
				_add_toy(out, placed, g, &"cryo_tank", pos, -side, 2.2, 4.0, side)
			&"skylight_vault":
				_add_toy(out, placed, g, &"fuel_drum", pos, app, 2.2, 4.0, -app)
				_add_toy(out, placed, g, &"brazier", pos, side, 2.4, 4.5, -side)
				_add_toy(out, placed, g, &"spark_box", pos, -side, 2.4, 4.5, side)
			&"electric_cage":
				out.append({"kind": &"cage_charge", "at": pos, "approach": app, "yaw": atan2(-app.x, -app.z)})
				_add_toy(out, placed, g, &"rubber_pad", pos, app, 2.8, 4.8, -app)
				_add_toy(out, placed, g, &"cryo_tank", pos, side, 2.8, 4.8, -side)
				_add_toy(out, placed, g, &"loose_steel", pos, -side, 2.8, 4.8, side)
				_add_toy(out, placed, g, &"loose_steel", pos, -app, 2.8, 4.8, app)

	for i in pois.size():
		var poi: Dictionary = pois[i]
		var pk: StringName = poi.get("kind", &"")
		if pk != &"island" and pk != &"ruin_cluster" and pk != &"ship" and pk != &"wall":
			continue
		var origin: Dictionary = anchor_by_poi.get(i, {})
		if origin.is_empty():
			continue
		var opos: Vector3 = origin.pos
		var oapp: Vector3 = origin.approach
		var oside := Vector3(-oapp.z, 0.0, oapp.x)
		_add_toy(out, placed, g, &"brazier", opos, oapp, 4.5, 7.5, -oapp)
		_add_toy(out, placed, g, &"rubber_pad", opos, oside, 4.5, 7.5, -oside, 30.0)
	return out


static func _add_toy(out: Array[Dictionary], placed: Array[Vector3], g: CityTerrainGenerator,
		kind: StringName, origin: Vector3, dir: Vector3, min_r: float, max_r: float,
		approach: Vector3, tilt_deg := 0.0) -> void:
	var at := _find_footing(g, origin, dir, min_r, max_r, placed)
	if at == Vector3.INF:
		at = _nudged_footing(g, origin, placed)
	if at == Vector3.INF:
		if not _clear_of(origin, placed):
			push_warning("ToyProps: skipping overlapping fallback for %s at %s" % [kind, origin])
			return
		push_warning("ToyProps: no footing for %s near %s; using anchor origin" % [kind, origin])
		at = origin
	placed.append(at)
	var e := {"kind": kind, "at": at, "approach": approach}
	if tilt_deg != 0.0:
		e["tilt_deg"] = tilt_deg
	out.append(e)


static func _find_footing(g: CityTerrainGenerator, origin: Vector3, dir: Vector3, min_r: float, max_r: float,
		avoid: Array[Vector3] = []) -> Vector3:
	var d := _flat_dir(dir, Vector3.FORWARD)
	var side := Vector3(-d.z, 0.0, d.x)
	for pass_i in 2:
		var r := min_r
		while r <= max_r + 0.001:
			if pass_i == 0:
				for lat: float in [0.0, 1.2, -1.2, 2.4, -2.4]:
					var c := origin + d * r + side * lat
					var p := _footing_at(g, c, origin.y)
					if p != Vector3.INF and _clear_of(p, avoid):
						return p
			else:
				for k in 12:
					var rd := d.rotated(Vector3.UP, TAU * float(k) / 12.0)
					var c := origin + rd * r
					var p := _footing_at(g, c, origin.y)
					if p != Vector3.INF and _clear_of(p, avoid):
						return p
			r += 0.5
	return Vector3.INF


static func _nudged_footing(g: CityTerrainGenerator, origin: Vector3, avoid: Array[Vector3]) -> Vector3:
	for k in 8:
		var rd := Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 8.0)
		for dist: float in [MIN_SPACING, MIN_SPACING * 2.0]:
			var c := origin + rd * dist
			var p := _footing_at(g, c, origin.y)
			if p != Vector3.INF and _clear_of(p, avoid):
				return p
	return Vector3.INF


static func _footing_at(g: CityTerrainGenerator, base: Vector3, ref_y: float) -> Vector3:
	var y := ref_y + 1.5
	var y_lo := maxf(ref_y - 3.0, 0.5)
	while y >= y_lo:
		var p := Vector3(base.x, y, base.z)
		if g.is_solid(p) and not g.is_solid(p + Vector3.UP * 1.2):
			return p
		y -= 0.25
	return Vector3.INF


static func _clear_of(p: Vector3, avoid: Array[Vector3]) -> bool:
	for q in avoid:
		if Vector2(p.x - q.x, p.z - q.z).length() < MIN_SPACING:
			return false
	return true


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var h := Vector3(v.x, 0.0, v.z)
	if h.length_squared() < 1e-6:
		return fallback
	return h.normalized()


func _process(dt: float) -> void:
	super._process(dt)
	_proxy_clock += dt
	if _proxy_clock < 0.5:
		return
	_proxy_clock = 0.0
	if city == null:
		return
	for key in _proxies.keys():
		var idx := int(key)
		var proxy: Variant = _proxies.get(idx)
		if not (proxy is Node3D) or not is_instance_valid(proxy):
			_proxies.erase(idx)
			continue
		var at: Vector3 = (proxy as Node3D).position
		if city.flood.level > at.y + 1.5:
			(proxy as Node3D).free()
			_proxies.erase(idx)
			_waiting.erase(idx)


func _spawn(e: Dictionary) -> void:
	var idx := int(e.get("idx", -1))
	if _proxies.has(idx):
		var proxy: Variant = _proxies[idx]
		if proxy is Node3D and is_instance_valid(proxy):
			(proxy as Node3D).free()
		_proxies.erase(idx)
	var kind: StringName = e.get("kind", &"")
	var at: Vector3 = e.at
	match kind:
		&"cage_charge":
			var charge := CageCharge.new()
			charge.city = city
			charge.position = at
			charge.yaw = float(e.get("yaw", 0.0))
			add_child(charge)
		&"loose_steel":
			var body := city.bodies.spawn(at + Vector3.UP * 0.6, 0.55, Mat.STEEL)
			if body != null:
				_bodies.append(body)
		_:
			if not SCENES.has(kind):
				return
			var prop := (SCENES[kind] as PackedScene).instantiate() as ToyProp
			_configure(prop, e)
			prop.setup(city, e.get("approach", Vector3.FORWARD), false)
			add_child(prop)
