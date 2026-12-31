class_name SlickSurgeRelic
extends Relic
## Hyper cadence and raft thrust, at the cost of leaving freshly sprayed solids soaked and slippery.


const SOAK := {"wetness": 0.8}
const SOAK_SECONDS := 6.0
const SOAK_RATE := 10.0


func id() -> StringName:
	return &"slick_surge"


func title() -> String:
	return "Slick Surge"


func blurb() -> String:
	return "Hyper cadence & raft thrust—wet slippery builds."


func tier() -> StringName:
	return &"chaotic"


func modify(stat: StringName, v: float) -> float:
	if stat == Stats.FIRE_RATE:
		return v * (1.7 + 0.35 * float(stacks - 1))
	if stat == Stats.RECOIL:
		return v * (1.6 + 0.3 * float(stacks - 1))
	return v


func on_impact(shot: Shot, hit: Dictionary) -> void:
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return
	if hit.get("kind", &"") == &"water":
		return
	var city := sprayer.player.city
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	var radius := maxf(SiphonSprayer.STAMP_RADIUS, float(shot.radius) + 0.1)
	city.world.add_element_sphere(point, radius, SOAK, SOAK_SECONDS, SOAK_RATE)
	if sprayer.player.is_inside_tree() and sprayer.player.get_world_3d() != null:
		ToyProp.splash_in_radius(sprayer.player.get_world_3d().direct_space_state, point, radius, -1, SOAK)
