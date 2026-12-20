class_name ReboundChargeRelic
extends Relic
## Rubber and Steam bounces charge the next 3 shots plus 2 a stack to fire larger and free.


var _shots_left := 0


func id() -> StringName:
	return &"rebound_charge"


func title() -> String:
	return "Rebound Charge"


func blurb() -> String:
	return "Rubber and Steam launches supercharge next shots."


func on_bounce(source: StringName) -> void:
	if source == &"rubber" or source == &"charged_rubber" or source == &"steam":
		_shots_left = 3 + 2 * (stacks - 1)


func on_shot(shot: Shot) -> void:
	if _shots_left <= 0:
		return
	_shots_left -= 1
	shot.radius *= 1.8
	shot.cost = 0


func tier() -> StringName:
	return &"uncommon"
