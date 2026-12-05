class_name ContactRules
extends Node
## What happens where two pieces touch, from BondServer.part_contact. Steel scraped fast along steel, concrete or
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
var _clock := 0.0
var sparks := 0 ## thrown so far


func _ready() -> void:
	city.bonds.part_contact.connect(_on_contact)
	city.bridge.part_made.connect(func(p: RigidBody3D, f: RefCounted) -> void:
		if (f as VoxelFragment).get_materials().has(Mat.RUBBER):
			_rubber.append(p))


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
		var f: VoxelFragment = city.bridge.fragment_of(p)
		if f and f.get_charge() >= HELD:
			p.set_meta(&"static", true)


func _on_contact(part: RigidBody3D, other: Node, point: Vector3, normal: Vector3, _impulse: Vector3) -> void:
	var f: VoxelFragment = city.bridge.fragment_of(part)
	if f == null:
		return
	if not _kind.has(part): # ponytail: read once; a piece dug down to other material keeps its first reading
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
	var body := city.bonds.body_of(part)
	var rel := (body.linear_velocity if body else part.linear_velocity) - ((other as RigidBody3D).linear_velocity if other is RigidBody3D else Vector3.ZERO)
	if (rel - normal * rel.dot(normal)).length() < SCRAPE:
		return
	_next_spark[part] = now + SPARK_EVERY
	if not STEEL.has(f.get_material(point - normal * 0.2)) and not STEEL.has(f.get_material(point + normal * 0.2)):
		return
	if _strikes(other, point, normal):
		city.world.add_element_sphere(point, SPRAY, SPARK, SPARK_LASTS, 20.0)
		sparks += 1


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
	var g: VoxelFragment = city.bridge.fragment_of(other as RigidBody3D) if other is RigidBody3D else null
	if g:
		return maxi(g.get_material(point + normal * 0.2), g.get_material(point - normal * 0.2))
	var hit := city.world.raycast(point + normal * 0.3, -normal, 0.6)
	if hit.is_empty():
		hit = city.world.raycast(point - normal * 0.3, normal, 0.6)
	return hit.get("material", -1)


## A charged rubber piece touching another piece or body hands it its charge.
func _discharge(part: RigidBody3D, other: Node, point: Vector3) -> void:
	if not other is PhysicsBody3D or city.bonds.body_of(part) == other or (city.bridge.fragment_of(part) as VoxelFragment).get_charge() >= HELD:
		return # terrain earths nothing here; and while it is still being struck, it is not yet holding
	part.remove_meta(&"static")
	city.world.add_element_sphere(point, 0.6, {"charge": 1.0}, 0.3, 20.0)
	var c := other.get_node_or_null(^"Chem") as ChemBody
	if c:
		c.add(&"charged", 1.0)
