class_name FloodHazards
extends Node3D
## Timed hazards floating on the flood: oil slicks that explode when lit, shock rings, scalding and chilled water.
## They ride the water, give their state to the swimmers and hulls in them, and never become terrain.

const SLICK_LIFE := 90.0 ## seconds an unlit one floats
const SLICK_BLAST_RADIUS := 4.0
const SLICK_BLAST_POWER := 4
const SLICK_BLAST_HEAT := 800.0
const SHOCK_LIFE := 2.0
const TEMP_LIFE := 10.0 ## seconds water stays hot or chilled
const LIFE := {&"slick": SLICK_LIFE, &"shock": SHOCK_LIFE, &"hot": TEMP_LIFE, &"chill": TEMP_LIFE}
const FADE := 2.0 ## seconds a zone takes to fade out
const MAX_ZONES := 32
const HOT := 60.0 ## degrees C past which water scalds
const CHILL := -30.0 ## degrees C of chilled water
const MILD := 20.0 ## degrees C of water nothing has heated or chilled
const DEPTH := 2.0 ## metres under the surface a zone is felt
const ABOVE := 0.3 ## and over it
const EVERY := 0.2 ## seconds between looks for fire and for hulls
const COLORS := {&"slick": Color(0.12, 0.08, 0.15, 0.7), &"shock": Color(0.5, 0.7, 1.0, 0.6),
	&"hot": Color(1.0, 0.85, 0.8, 0.45), &"chill": Color(0.65, 0.95, 1.0, 0.55)}


## One round patch of the surface.
class Zone extends MeshInstance3D:
	var kind: StringName
	var radius := 0.0
	var life := 0.0
	var burning := false
	var charge := 0.0
	var temperature := MILD ## only hot and chill zones change it


var zones: Array[Zone] = [] ## oldest first

var _clock := 0.0
var _disc := CylinderMesh.new()
var _looks := {} ## COLORS key -> material

@onready var city: CityWorld = get_parent()


func _ready() -> void:
	_disc.top_radius = 1.0
	_disc.bottom_radius = 1.0
	_disc.height = 0.06
	_disc.rings = 0
	for k: StringName in COLORS:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = COLORS[k]
		_looks[k] = m
	if city:
		if city.is_node_ready():
			_connect_world()
		else:
			city.ready.connect(_connect_world, CONNECT_ONE_SHOT)


func _connect_world() -> void:
	if is_instance_valid(city.world) and not city.world.exploded.is_connected(_on_exploded):
		city.world.exploded.connect(_on_exploded)


## A shot of `carrier` with `state` reaching the water at `at`: fuel or oil leaves a slick, charged, hot or chilled
## water its own zone, joined to one of the same kind within `radius`. Fire in the shot lights the slicks there.
func add(at: Vector3, carrier: int, state: Dictionary, radius := 2.0) -> void:
	position.y = city.flood.level
	var kind := _kind(carrier, state)
	if kind != &"":
		var z := _same(kind, at, radius)
		if z == null:
			z = _make(kind, at)
		z.radius = maxf(z.radius, radius)
		z.scale = Vector3(z.radius, 1.0, z.radius)
		z.life = float(LIFE[kind])
		if kind == &"shock":
			z.charge = maxf(z.charge, float(state[&"charge"]))
			_shock_slicks(z)
		elif kind == &"hot":
			z.temperature = maxf(z.temperature, float(state[&"temperature"]))
		elif kind == &"chill":
			z.temperature = CHILL
	if float(state.get(&"fire_strength", 0.0)) > ChemBody.WRITE:
		ignite(at)


## Detonates every slick overlapping a new shock zone.
func _shock_slicks(z: Zone) -> void:
	var lit: Array[Zone] = []
	for other in zones:
		if other.kind == &"slick" and Vector2(other.position.x - z.position.x, other.position.z - z.position.z).length() <= other.radius + z.radius:
			lit.append(other)
	for other in lit:
		_detonate(other)


## Detonates every slick `p` lies in.
func ignite(p: Vector3) -> void:
	var lit: Array[Zone] = []
	for z in zones:
		if z.kind == &"slick" and _over(z, p):
			lit.append(z)
	for z in lit:
		_detonate(z)


## {oil, burning, charge, temperature} felt at `p`, a point on or in the water. The temperature is what hot and chill
## zones make of a mild day: the air's is not felt through the water.
func at(p: Vector3) -> Dictionary:
	var out := {"oil": 0.0, "burning": false, "charge": 0.0, "temperature": MILD}
	var depth := city.flood.depth_at(p)
	if depth > DEPTH or depth < -ABOVE:
		return out
	var hottest := MILD
	var coldest := MILD
	for z in zones:
		if not _over(z, p):
			continue
		if z.kind == &"slick":
			out.oil = 1.0
			out.burning = out.burning or z.burning
		out.charge = maxf(out.charge, z.charge)
		hottest = maxf(hottest, z.temperature)
		coldest = minf(coldest, z.temperature)
	out.temperature = hottest + coldest - MILD # hot and chilled together cancel
	return out


func _physics_process(dt: float) -> void:
	position.y = city.flood.level
	for i in range(zones.size() - 1, -1, -1):
		var z := zones[i]
		z.life -= dt
		z.transparency = 1.0 - clampf(z.life / FADE, 0.0, 1.0)
		if z.life <= 0.0:
			_drop(i)
	_clock += dt
	if _clock < EVERY or zones.is_empty():
		return
	_clock = 0.0
	var hulls := _hulls()
	var lit: Array[Zone] = []
	for z in zones:
		if z.kind == &"slick" and _fire_in(z, hulls):
			lit.append(z)
	for z in lit:
		_detonate(z)
	for z in zones:
		var values := _values(z)
		for hull: Array in hulls:
			var contact := _contact(z, hull[1])
			if _over(z, contact):
				city.world.add_element_sphere(contact, 0.6, values, EVERY * 1.5, 20.0)


static func _kind(carrier: int, state: Dictionary) -> StringName:
	if carrier == Mat.FUEL or (carrier == Mat.WATER and float(state.get(&"oil", 0.0)) > ChemBody.WRITE):
		return &"slick"
	if carrier != Mat.WATER:
		return &""
	if float(state.get(&"charge", 0.0)) > ChemBody.WRITE:
		return &"shock"
	if float(state.get(&"temperature", 20.0)) > HOT:
		return &"hot"
	if float(state.get(&"frost", 0.0)) > ChemBody.WRITE:
		return &"chill"
	return &""


func _same(kind: StringName, p: Vector3, radius: float) -> Zone:
	for z in zones:
		if z.kind == kind and Vector2(p.x - z.position.x, p.z - z.position.z).length() <= radius:
			return z
	return null


func _make(kind: StringName, p: Vector3) -> Zone:
	if zones.size() >= MAX_ZONES:
		_drop(0)
	var z := Zone.new()
	z.kind = kind
	z.mesh = _disc
	z.material_override = _looks[kind]
	z.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	z.position = Vector3(p.x, 0.0, p.z) # this node is at the flood's level
	add_child(z)
	zones.append(z)
	return z


func _drop(i: int) -> void:
	zones[i].queue_free()
	zones.remove_at(i)


func _detonate(z: Zone) -> void:
	var idx := zones.find(z)
	if idx < 0:
		return
	var p := Vector3(z.position.x, city.flood.level, z.position.z)
	_drop(idx)
	city.world.explode(p, SLICK_BLAST_RADIUS, SLICK_BLAST_POWER, SLICK_BLAST_HEAT)


func _on_exploded(center: Vector3, radius: float, _result: Dictionary) -> void:
	var reach := radius * Blast.REACH_SCALE
	var lit: Array[Zone] = []
	for z in zones:
		if z.kind == &"slick" and Vector3(z.position.x, city.flood.level, z.position.z).distance_to(center) <= reach + z.radius:
			lit.append(z)
	for z in lit:
		_detonate(z)


func _over(z: Zone, p: Vector3) -> bool:
	return Vector2(p.x - z.position.x, p.z - z.position.z).length() <= z.radius


## [body, box] of each fragment body that stands in the surface.
func _hulls() -> Array:
	var out := []
	var level := city.flood.level
	for b in city.bodies.all():
		var mesh := b.get_node_or_null(^"VoxelMesh") as MeshInstance3D
		if mesh == null:
			continue
		var box := b.global_transform * mesh.get_aabb()
		if box.position.y <= level + ABOVE and box.end.y >= level - ABOVE:
			out.append([b, box])
	return out


## The point of `box` at the surface nearest the middle of `z`.
func _contact(z: Zone, box: AABB) -> Vector3:
	return Vector3(z.position.x, city.flood.level, z.position.z).clamp(box.position, box.end)


## Fire within a slick: a burning hull touching it or burning terrain standing in it.
func _fire_in(z: Zone, hulls: Array) -> bool:
	for hull: Array in hulls:
		if _over(z, _contact(z, hull[1])) and city.bodies.fragment_of(hull[0]).is_burning():
			return true
	var reach := Vector3(z.radius, 0.5, z.radius)
	for p in city.world.get_burning_points(AABB(z.global_position - reach, reach * 2.0), 16):
		if _over(z, p):
			return true
	return false


## What a zone gives the voxels of a hull.
func _values(z: Zone) -> Dictionary:
	match z.kind:
		&"slick":
			return {"oil": 1.0}
		&"shock":
			return {"charge": z.charge}
		&"chill":
			return {"temperature": z.temperature, "frost": 1.0}
	return {"temperature": z.temperature}
