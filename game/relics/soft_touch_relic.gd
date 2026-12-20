class_name SoftTouchRelic
extends Relic
## Landing on player-sprayed voxels cushions falls, shrinking hyperbolically with stacks.


func id() -> StringName:
	return &"soft_touch"


func title() -> String:
	return "Soft Touch"


func blurb() -> String:
	return "Your own sprayed builds cushion falls."


func on_land(_material: int, _impact_speed: float, built: bool) -> float:
	# shortcut: knockback dampening is not wired, add when a knockback hook exists
	return 1.0 / (1.0 + 0.55 * stacks) if built else 1.0
