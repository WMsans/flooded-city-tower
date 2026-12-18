class_name JetRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): the old Jet nozzle, as a relic.


func id() -> StringName:
	return &"jet"


func title() -> String:
	return "Jet"


func blurb() -> String:
	return "Shots become a fast thin beam."


func color() -> Color:
	return Color(0.3, 0.7, 1.0)


func on_shot(shot: Shot) -> void:
	shot.delivery = &"beam"
	shot.speed = 45.0
	shot.gravity = 4.0
	shot.radius = 0.35
	shot.cooldown = 0.03
	shot.recoil = 2.2
