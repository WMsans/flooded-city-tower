class_name MortarRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): the old Mortar nozzle, as a relic.


func id() -> StringName:
	return &"mortar"


func title() -> String:
	return "Mortar"


func blurb() -> String:
	return "Shots become slow heavy globs."


func color() -> Color:
	return Color(0.7, 0.5, 0.3)


func on_shot(shot: Shot) -> void:
	shot.delivery = &"glob"
	shot.cost = 4
	shot.radius = 1.1
	shot.speed = 14.0
	shot.gravity = 18.0
	shot.cooldown = 0.6
	shot.recoil = 1.5
