class_name Bucket
extends RigidBody3D
## A bucket: filled from the flood (water) or from fuel drums / oiled ground (oil), thrown out as a splash that wets or
## oils what it lands on. Water poured into a hollow stays there as voxel water; oil coats nearby bodies as well.

const SPLASH := 1.5 ## radius, metres
const POOL := 0.75 ## radius of the water left in a hollow
const SOAK := 20.0 ## how fast the splash wets/oils what it lands on: through within its half second

var contents: StringName = &"" ## &"", &"water", or &"oil"
var full: bool:
	get:
		return contents != &""
	set(v):
		if not v:
			contents = &""
		elif contents == &"":
			contents = &"water"


func _ready() -> void:
	add_to_group(&"item")


## Fills from the flood / voxel water (&"water") or from an oily voxel / oiled surface (&"oil") at `at`.
func fill(city: CityWorld, at: Variant = null) -> bool:
	var p: Vector3 = at if at != null else global_position
	if city.flood.depth_at(p) > 0.0 or city.world.is_in_liquid(p):
		contents = &"water"
		return true
	if _oil_at(city, p):
		contents = &"oil"
		return true
	return full


func splash(city: CityWorld, at: Vector3) -> void:
	if not full:
		return
	var what := contents
	contents = &""
	if what == &"oil":
		city.world.add_element_sphere(at, SPLASH, {"oil": 1.0}, 0.5, SOAK)
		for cb in ChemBody._all:
			if is_instance_valid(cb) and is_instance_valid(cb.body) and cb.body.global_position.distance_to(at) <= SPLASH:
				cb.add(&"oiled", 1.0)
		return
	city.world.add_element_sphere(at, SPLASH, {"wetness": 1.0, "temperature": 20.0}, 0.5, SOAK) # cooled too: a burning cell boils water off
	if _hollow(city.world, at):
		city.world.build_sphere(at, POOL, Mat.WATER)


## Whether `p` is in or touching an oily material (e.g. a fuel drum) or an oiled surface.
static func _oil_at(city: CityWorld, p: Vector3) -> bool:
	if city.world.get_chemistry(p).get("oil", 0.0) > 0.3:
		return true
	var mat_set := city.world.material_set
	for d in [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var hit := city.world.raycast(p - d * 0.6, d, 1.2)
		if hit.is_empty():
			continue
		var m := int(hit.get("material", -1))
		if mat_set != null and m >= 0 and m < mat_set.materials.size():
			var def: VoxelMaterialDef = mat_set.materials[m]
			if def != null and def.chem_oily:
				return true
		var inside: Vector3 = hit.position - hit.normal * 0.25
		if city.world.get_chemistry(inside).get("oil", 0.0) > 0.3:
			return true
	return false


## A floor under the point and walls round it close enough to hold a pool.
static func _hollow(world: VoxelWorld, at: Vector3) -> bool:
	if world.raycast(at, Vector3.DOWN, 1.0).is_empty():
		return false
	for d in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if world.raycast(at, d, 1.2).is_empty():
			return false
	return true
