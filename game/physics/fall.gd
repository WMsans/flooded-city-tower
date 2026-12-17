class_name Fall
## How much a landing hurts, by how hard what is landed on is: soft things cushion it, and deep water breaks any fall.
## Players and mutants land by the same rule.

const SAFE: Array[float] = [16.0, 15.0, 13.0, 11.0, 9.0, 8.0] ## m/s a landing may have and not hurt, by hardness 0..5
const FALL_HURT := 8.0 ## health per m/s beyond it
const UNKNOWN := 3 ## the hardness taken for what has no voxels


## Health lost landing at `speed` m/s on `hardness`.
static func hurt(speed: float, hardness: int, in_deep_water: bool) -> float:
	if in_deep_water:
		return 0.0
	return maxf(speed - SAFE[clampi(hardness, 0, SAFE.size() - 1)], 0.0) * FALL_HURT


## Health lost landing at `speed` on `collider` at `point` of the city.
static func landing(city: CityWorld, collider: Object, point: Vector3, speed: float) -> float:
	var material: int = Surface.read(city, collider, -1, point).material
	var hardness: int = city.world.material_set.materials[material].hardness if material >= 0 else UNKNOWN
	return hurt(speed, hardness, city.flood.depth_at(point) >= Player.DEEP)
