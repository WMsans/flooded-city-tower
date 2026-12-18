class_name WideCoatRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): the old Wide Coat nozzle, as a relic.


func id() -> StringName:
	return &"wide_coat"


func title() -> String:
	return "Wide Coat"


func blurb() -> String:
	return "Shots paint a thin skin over what they hit."


func color() -> Color:
	return Color(0.95, 0.25, 0.8)


func on_shot(shot: Shot) -> void:
	shot.delivery = &"cone"
	shot.radius = 1.5
	shot.speed = 0.0
	shot.gravity = 0.0
	shot.cooldown = 0.12
	shot.recoil = 0.2
