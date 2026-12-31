class_name VolatileSparksRelic
extends Relic
## Giant fast tank whose impacts shower live sparks that can light timber or detonate oil.


const SPARK := {"temperature": 500.0, "fire_strength": 0.8}
const SPARK_LIFE := 0.5
const SPARK_RATE := 10.0


func id() -> StringName:
	return &"volatile_sparks"


func title() -> String:
	return "Volatile Sparks"


func blurb() -> String:
	return "Giant fast tank—impacts shower live sparks."


func tier() -> StringName:
	return &"chaotic"


func modify(stat: StringName, v: float) -> float:
	if stat == Stats.TANK_CAPACITY:
		return v * pow(1.8, stacks)
	if stat == Stats.SHOT_SPEED:
		return v * (1.5 + 0.25 * float(stacks - 1))
	return v


func on_impact(shot: Shot, hit: Dictionary) -> void:
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return
	var city := sprayer.player.city
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	var radius := maxf(SiphonSprayer.STAMP_RADIUS, float(shot.radius) + 0.1)
	city.world.add_element_sphere(point, radius, SPARK, SPARK_LIFE, SPARK_RATE)
	if sprayer.player.is_inside_tree() and sprayer.player.get_world_3d() != null:
		ToyProp.splash_in_radius(sprayer.player.get_world_3d().direct_space_state, point, radius, -1, SPARK)
