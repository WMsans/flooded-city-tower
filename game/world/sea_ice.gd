class_name SeaIce
extends Node
## Floating sea-ice crusts made by frost shots on open water. Each slab melts away after a while: slower by day,
## faster in harmful night water, and faster still on a Surge night.

const MELT_DAY := 25.0 ## seconds a crust lasts by day
const MELT_NIGHT := 10.0 ## seconds it lasts in harmful night water
const RADIUS := 1.25 ## m, half the 2.5 m width of a crust
const HALF_THICK := 0.25 ## m, half the 0.5 m thickness
const CUT_HALF := Vector3(2.0, 1.0, 2.0) ## boxes that trim the spawned ball down to the slab

@export var city: CityWorld

var _crusts: Array[Dictionary] = [] ## {body: WeakRef, left: seconds}


func _ready() -> void:
	if city == null:
		city = get_parent() as CityWorld


## Freezes a 2.5 m wide, 0.5 m thick Mat.ICE slab on the water at `at`. Null when no body can be spawned.
func crust(at: Vector3, exclude: Array[RID] = []) -> RigidBody3D:
	if city == null or city.bodies == null or city.flood == null:
		return null
	var centre := Vector3(at.x, city.flood.level, at.z)
	var body := city.bodies.spawn(centre, RADIUS, Mat.ICE, exclude)
	if body == null:
		return null
	var frag := city.bodies.fragment_of(body)
	if frag != null:
		var p := body.global_position
		var offset := Vector3.UP * (HALF_THICK + CUT_HALF.y)
		frag.dig_box(Transform3D(Basis(), p + offset), CUT_HALF, 250, true)
		frag.dig_box(Transform3D(Basis(), p - offset), CUT_HALF, 250, true)
	_crusts.append({"body": weakref(body), "left": _melt_time()})
	return body


## True when a live sea-ice crust already sits within `radius` metres horizontally of `at`.
func has_crust_near(at: Vector3, radius: float) -> bool:
	var r_sq := radius * radius
	for entry: Dictionary in _crusts:
		var body := (entry.body as WeakRef).get_ref() as RigidBody3D
		if body == null or body.is_queued_for_deletion():
			continue
		var dx := body.global_position.x - at.x
		var dz := body.global_position.z - at.z
		if dx * dx + dz * dz <= r_sq:
			return true
	return false


## Forgets every crust: a restart starts with none.
func clear() -> void:
	_crusts.clear()


func _exit_tree() -> void:
	clear()


func _physics_process(dt: float) -> void:
	for i in range(_crusts.size() - 1, -1, -1):
		var entry: Dictionary = _crusts[i]
		var body := (entry.body as WeakRef).get_ref() as RigidBody3D
		if body == null or body.is_queued_for_deletion():
			_crusts.remove_at(i)
			continue
		var left := float(entry.left) - dt
		if left <= 0.0:
			_crusts.remove_at(i)
			city.bodies._retire(body)
		else:
			entry.left = left


func _melt_time() -> float:
	return MELT_NIGHT if city.flood.harmful else MELT_DAY
