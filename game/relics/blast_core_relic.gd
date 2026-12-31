class_name BlastCoreRelic
extends Relic
## Doubles oil explosion radius and launch impulse, and makes every few shots splash live oil on impact.


const CORE_STATS: Array[StringName] = [Stats.BLAST_RADIUS, Stats.BLAST_IMPULSE]
const OIL_SPLASH := {"oil": 0.5}
const OIL_LIFE := 0.6
const OIL_RATE := 20.0
const MARK := &"blast_core_oil"

var _shots := 0


func id() -> StringName:
	return &"blast_core"


func title() -> String:
	return "Blast-Core"


func blurb() -> String:
	return "Double Oil explosions—shots periodically drip Oil."


func tier() -> StringName:
	return &"chaotic"


func modify(stat: StringName, v: float) -> float:
	if stat in CORE_STATS:
		return v * (2.0 + 0.4 * float(stacks - 1))
	return v


func on_shot(shot: Shot) -> void:
	_shots += 1
	if _shots >= maxi(3, 7 - stacks):
		_shots = 0
		shot.state[MARK] = true


func on_impact(shot: Shot, hit: Dictionary) -> void:
	if not bool(shot.state.get(MARK, false)):
		return
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return
	var city := sprayer.player.city
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	var radius := maxf(SiphonSprayer.STAMP_RADIUS, float(shot.radius) + 0.1)
	city.world.add_element_sphere(point, radius, OIL_SPLASH, OIL_LIFE, OIL_RATE)
	if sprayer.player.is_inside_tree() and sprayer.player.get_world_3d() != null:
		ToyProp.splash_in_radius(sprayer.player.get_world_3d().direct_space_state, point, radius, -1, OIL_SPLASH)
