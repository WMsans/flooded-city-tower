class_name Borrow
extends Node
## One row of the borrowing table: what a device takes from the piece it is glued to, or that touches its mouth.
## DeviceStates runs it at 10 Hz; source() is read again whenever a row acts, so a piece burnt away or split mid-use
## is simply no source.

const REACH := 0.4 ## metres past the device's face its mouth reaches

var device: TkDevice
var states: DeviceStates
var mouth := Vector3.DOWN ## in the part's frame, where it takes from when nothing is glued; ZERO: glued only
var reach := 0.0 ## past its face; 0: REACH

var _ray := PhysicsRayQueryParameters3D.new()


static func for_device(name: StringName) -> Borrow:
	var path := "res://game/behaviours/borrow/%s.gd" % name
	return (load(path) as Script).new() if ResourceLoader.exists(path) else null


## {part (null for terrain), material, state (as Surface.read_hit), point, normal} of the largest piece glued to it,
## else of whatever touches its mouth; {} when there is none.
func source() -> Dictionary:
	if states and states.city == null and is_inside_tree():
		states.city = get_tree().get_first_node_in_group(&"city") as CityWorld # asked before its first turn
	if states == null or states.city == null or not is_instance_valid(device) or device.part == null or not device.part.is_inside_tree():
		return {}
	var city := states.city
	var part := device.part
	var from := part.global_position
	var to: Vector3
	var glued := _glued(city, part)
	if glued:
		to = glued.global_position + (glued.global_position - from).normalized()
	elif mouth != Vector3.ZERO:
		var size: Vector3 = DeviceTable.SPECS[part.get_meta(&"device")][2]
		var d := mouth.normalized()
		to = from + part.global_basis.orthonormalized() * (d * (absf(d.dot(size * 0.5)) + (reach if reach > 0.0 else REACH)))
	else:
		return {}
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = 1
	var hit := part.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return {}
	var st := Surface.read_hit(city, hit)
	if st.part == part or (st.part != null and city.bridge.fragment_of(st.part) == null) or st.material < 0:
		return {} # itself, or another device
	var f: VoxelFragment = city.bridge.fragment_of(st.part) if st.part else null
	if f: # a piece's state is the whole piece's: one point on a thin piece can fall between its cells
		st.wetness = maxf(st.wetness, f.get_wetness())
		st.charge = maxf(st.charge, f.get_charge())
		st.burning = st.burning or f.is_burning()
		st.frost = maxf(st.frost, f.get_chemistry(st.part.global_position).get("frost", 0.0))
	return {"part": st.part, "material": st.material, "state": st, "point": hit.position, "normal": hit.normal}


func _glued(city: CityWorld, part: RigidBody3D) -> RigidBody3D:
	var best: RigidBody3D = null
	var most := 0.0
	for p: RigidBody3D in city.bonds.get_bonds(part):
		var f: VoxelFragment = city.bridge.fragment_of(p) if is_instance_valid(p) else null
		if f and f.get_volume() > most:
			most = f.get_volume()
			best = p
	return best


## A piece's box, in its own frame: its mesh's bounds (a fragment's collision boxes go to its island).
static func bounds(part: RigidBody3D) -> AABB:
	var m := part.get_node_or_null(^"VoxelMesh") as MeshInstance3D
	return m.get_aabb() if m else AABB(Vector3.ONE * -0.25, Vector3.ONE * 0.5)


## The definition of material `m` in the city's set: its friction, bounce, hardness and the rest. Null if none.
static func material_def(m: int) -> VoxelMaterialDef:
	if m < 0:
		return null
	var list: Array = Mat.set_().materials
	return list[m] as VoxelMaterialDef if m < list.size() else null


## Whether a cut at `power` takes `material`: a harder one is left whole, and a piece built of it tears empty.
static func cuttable(material: int, power: int) -> bool:
	var d := material_def(material)
	return d != null and d.hardness <= power


## How much it scales the device's strength (DeviceStates.OUTPUT), given its source.
func factor(_s: Dictionary) -> float:
	return 1.0


## Each turn, after the shared states.
func tick(_s: Dictionary, _span: float) -> void:
	pass


## Gives `at` the state `st`, as a body cut from a piece keeps the piece's.
static func paint(city: CityWorld, at: Vector3, radius: float, st: Dictionary) -> void:
	var v := {}
	if st.get("wetness", 0.0) > 0.3:
		v.wetness = st.wetness
	if st.get("frost", 0.0) > 0.5 or st.get("temperature", 20.0) < -10.0:
		v.temperature = minf(st.get("temperature", -30.0), -30.0)
	if st.get("burning", false):
		v.temperature = 600.0
		v.fire_strength = 1.0
	if st.get("charge", 0.0) > 0.3:
		v.charge = st.charge
	if not v.is_empty():
		city.world.add_element_sphere(at, radius, v, 0.3, 8.0)
