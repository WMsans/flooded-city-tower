class_name WideCoatRelic
extends Relic
## Rare geometry relic: makes impacts paint wide thin surface veneers instead of deep spheres.


func id() -> StringName:
	return &"wide_coat"


func title() -> String:
	return "Wide Coat"


func blurb() -> String:
	return "Paints wide thin surface veneers."


func color() -> Color:
	return Color(0.95, 0.25, 0.8)


func on_shot(shot: Shot) -> void:
	shot.veneer = true
	shot.veneer_scale = 3.0 + 0.8 * (stacks - 1)
