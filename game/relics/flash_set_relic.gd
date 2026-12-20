class_name FlashSetRelic
extends Relic
## Wet soft sprays harden on impact into Permafrost over a 1.0 m radius plus 0.8 m a stack.


const SOFT: Array[int] = [Mat.RUBBLE, Mat.SAND, Mat.SLUDGE]
const WET := 0.3


func id() -> StringName:
	return &"flash_set"


func title() -> String:
	return "Flash-Set"


func blurb() -> String:
	return "Wet soft sprays harden instantly into Permafrost."


func on_impact(shot: Shot, hit: Dictionary) -> void:
	if shot.material not in SOFT:
		return
	if float(shot.state.get(&"wetness", shot.state.get("wetness", 0.0))) < WET:
		return
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return
	var kind: StringName = hit.get("kind", &"")
	if kind != &"terrain" and kind != &"fragment":
		return
	var city := sprayer.player.city
	var radius := 1.0 + 0.8 * float(stacks - 1)
	var pos: Vector3 = hit.get("position", Vector3.ZERO)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var build_at := pos + normal * (radius * 0.5)
	var col: Object = hit.get("collider")
	if col is RigidBody3D and city.bodies.fragment_of(col) != null:
		city.bodies.fragment_of(col).build_sphere(build_at, radius, Mat.PERMAFROST)
	elif col == city.world:
		city.world.build_sphere(build_at, radius, Mat.PERMAFROST)
	else:
		return
	city.built.mark(build_at, radius)


func tier() -> StringName:
	return &"uncommon"
