class_name Fall
## How much a landing hurts, by drop height and what is landed on: soft things cushion it, and deep water breaks any fall.

const SAFE_DROP := 5.0 ## metres fallen before landing hurts
const PER_METRE := 5.0 ## health per metre beyond SAFE_DROP, before the material's tier


## Health lost falling `drop_m` metres onto a surface of fall `tier`.
static func hurt(drop_m: float, tier: float, in_deep_water: bool) -> float:
	if in_deep_water:
		return 0.0
	return maxf(drop_m - SAFE_DROP, 0.0) * PER_METRE * tier


## Landing result for falling `drop_m` metres onto `collider` at `point` of the city.
static func landing(city: CityWorld, collider: Object, point: Vector3, drop_m: float) -> Dictionary:
	var material: int = Surface.read(city, collider, -1, point).material
	var tier := MatRules.fall_tier(material)
	var deep := city.flood.depth_at(point) >= Player.DEEP
	var built := city.built != null and city.built.has(point)
	return {
		"damage": hurt(drop_m, tier, deep),
		"material": material,
		"built": built,
	}
