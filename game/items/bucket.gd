class_name Bucket
extends RigidBody3D
## A bucket: filled from the flood, thrown out as a splash that wets what it lands on. Poured into a hollow, the water
## stays there as voxel water.

const SPLASH := 1.5 ## radius, metres
const POOL := 0.75 ## radius of the water left in a hollow
const SOAK := 20.0 ## how fast the splash wets and cools what it lands on: through within its half second

var full := false


func _ready() -> void:
	add_to_group(&"item")


## Fills from the flood when `at` (the bucket, or where a player dips it) is in it.
func fill(city: CityWorld, at: Variant = null) -> bool:
	var p: Vector3 = at if at != null else global_position
	if city.flood.depth_at(p) > 0.0:
		full = true
	return full


func splash(city: CityWorld, at: Vector3) -> void:
	if not full:
		return
	full = false
	city.world.add_element_sphere(at, SPLASH, {"wetness": 1.0, "temperature": 20.0}, 0.5, SOAK) # cooled too: a burning cell boils water off
	if _hollow(city.world, at):
		city.world.build_sphere(at, POOL, Mat.WATER)


## A floor under the point and walls round it close enough to hold a pool.
static func _hollow(world: VoxelWorld, at: Vector3) -> bool:
	if world.raycast(at, Vector3.DOWN, 1.0).is_empty():
		return false
	for d in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if world.raycast(at, d, 1.2).is_empty():
			return false
	return true
