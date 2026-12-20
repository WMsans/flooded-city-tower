class_name ContactRules
extends Node
## What happens where two pieces touch, from Bodies.touched. Steel scraped fast along steel, concrete or
## rubble throws sparks that light what lights. Rubber holds a charge it was struck with, and gives it up to the next
## piece or body it touches (a sleeping piece reports no touches, so the holding is looked for, not heard).

const SCRAPE := 3.0 ## m/s along the surface
const SPARK := {"temperature": 400.0, "fire_strength": 1.0}
const SPARK_EVERY := 0.1 ## seconds, per part
const SPRAY := 1.0 ## metres the sparks fly
const SPARK_LASTS := 0.2 ## seconds: a 0.1 s spark heats timber to 390° but leaves no offer to light it
const STRIKES: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL, Mat.CONCRETE, Mat.BROKEN_CONCRETE, Mat.RUBBLE, Mat.ROCK]
const STEEL: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL]
const HELD := 0.3 ## the charge a rubber piece must have had, over the whole of it, to hold it

var city: CityWorld
var _next_spark := {} ## part -> the time it may spark again
var _kind := {} ## part -> [has rubber, has steel]: a piece's materials, read once
var _rubber: Array = [] ## untyped: some are freed before they are dropped
var _steel: Array = [] ## untyped: steel pieces watched for continuous scraping
var _clock := 0.0
var sparks := 0 ## thrown so far


func _ready() -> void:
	city.bodies.touched.connect(_on_contact)
	city.bodies.body_made.connect(_read_kind)
	city.world.fragment_changed.connect(func(f: VoxelFragment, _r: Dictionary) -> void: # sprayed or painted on since
		var p := city.bodies.body_of(f)
		if p:
			_read_kind(p, f))


## What `p` is made of, read again whenever it changes: rubber holds charge, steel sparks.
func _read_kind(p: RigidBody3D, f: VoxelFragment) -> void:
	var m := f.get_materials()
	var rubber := m.has(Mat.RUBBER)
	var steel := m.has(Mat.STEEL) or m.has(Mat.RUSTED_STEEL)
	if rubber and not _rubber.has(p):
		_rubber.append(p)
	if steel and not _steel.has(p):
		_steel.append(p)
	if _kind.has(p):
		_kind[p] = [rubber, steel]


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock > 0.0:
		return
	_clock = 0.1
	var kept: Array = []
	for p: Variant in _rubber:
		if is_instance_valid(p):
			kept.append(p)
	_rubber = kept
	for p in _rubber:
		var f: VoxelFragment = city.bodies.fragment_of(p)
		if f and f.get_charge() >= HELD:
			p.set_meta(&"static", true)
	var now := Time.get_ticks_msec() / 1000.0
	var live_steel: Array = []
	for p: Variant in _steel:
		if not is_instance_valid(p):
			continue
		var b := p as RigidBody3D
		live_steel.append(b)
		if b.sleeping or now < _next_spark.get(b, 0.0):
			continue
		var s := PhysicsServer3D.body_get_direct_state(b.get_rid())
		if s == null or s.get_contact_count() == 0:
			continue
		var f: VoxelFragment = city.bodies.fragment_of(b)
		if f == null:
			continue
		for i in s.get_contact_count():
			var other := s.get_contact_collider_object(i) as Node
			if other and _try_spark(b, f, other, s.get_contact_collider_position(i), s.get_contact_local_normal(i), now):
				break
	_steel = live_steel


func _on_contact(part: RigidBody3D, other: Node, point: Vector3, _impulse: float) -> void:
	var f: VoxelFragment = city.bodies.fragment_of(part)
	if f == null:
		return
	if not _kind.has(part): # read once, and again after it changes
		var m := f.get_materials()
		_kind[part] = [m.has(Mat.RUBBER), m.has(Mat.STEEL) or m.has(Mat.RUSTED_STEEL)]
		part.tree_exiting.connect(func() -> void: _kind.erase(part); _next_spark.erase(part), CONNECT_ONE_SHOT)
	if _kind[part][0] and part.has_meta(&"static"):
		_discharge(part, other, point)
	if not _kind[part][1]:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _next_spark.get(part, 0.0):
		return
	_try_spark(part, f, other, point, _contact_normal(part, other), now)


func _try_spark(part: RigidBody3D, f: VoxelFragment, other: Node, point: Vector3, normal: Vector3, now: float) -> bool:
	var rel := part.linear_velocity - ((other as RigidBody3D).linear_velocity if other is RigidBody3D else Vector3.ZERO)
	if (rel - normal * rel.dot(normal)).length() < SCRAPE:
		return false
	_next_spark[part] = now + SPARK_EVERY
	if not STEEL.has(f.get_material(point - normal * 0.2)) and not STEEL.has(f.get_material(point + normal * 0.2)):
		return false
	if _strikes(other, point, normal):
		city.world.add_element_sphere(point, SPRAY, SPARK, SPARK_LASTS, 20.0)
		sparks += 1
		return true
	return false


func _contact_normal(part: RigidBody3D, other: Node) -> Vector3:
	var s := PhysicsServer3D.body_get_direct_state(part.get_rid())
	if s == null:
		return Vector3.UP
	var best_n := Vector3.UP
	var best_sq := -1.0
	for i in s.get_contact_count():
		if s.get_contact_collider_object(i) == other:
			var mag_sq := s.get_contact_impulse(i).length_squared()
			if mag_sq > best_sq:
				best_sq = mag_sq
				best_n = s.get_contact_local_normal(i)
	return best_n if best_n.length_squared() > 0.01 else Vector3.UP


## A striking material at the touch or round it: a touch is reported at one point per pair, but a slab scrapes with
## its whole face.
func _strikes(other: Node, point: Vector3, normal: Vector3) -> bool:
	var t1 := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized() * 0.4
	var t2 := normal.cross(t1).normalized() * 0.4
	for d: Vector3 in [Vector3.ZERO, t1, -t1, t2, -t2]:
		if STRIKES.has(_material_of(other, point + d, normal)):
			return true
	return false


func _material_of(other: Node, point: Vector3, normal: Vector3) -> int:
	var g: VoxelFragment = city.bodies.fragment_of(other as RigidBody3D) if other is RigidBody3D else null
	if g:
		return maxi(g.get_material(point + normal * 0.2), g.get_material(point - normal * 0.2))
	var hit := city.world.raycast(point + normal * 0.3, -normal, 0.6)
	if hit.is_empty():
		hit = city.world.raycast(point - normal * 0.3, normal, 0.6)
	return hit.get("material", -1)


## A charged rubber piece touching another piece or body hands it its charge; players never shock on rubber.
func _discharge(part: RigidBody3D, other: Node, point: Vector3) -> void:
	if other is Player or not other is PhysicsBody3D or part == other or (city.bodies.fragment_of(part) as VoxelFragment).get_charge() >= HELD:
		return # terrain earths nothing here; players insulate on rubber; and while it is still being struck, it is not yet holding
	part.remove_meta(&"static")
	city.world.add_element_sphere(point, 0.6, {"charge": 1.0}, 0.3, 20.0)
	var c := other.get_node_or_null(^"Chem") as ChemBody
	if c:
		c.add(&"charged", 1.0)
