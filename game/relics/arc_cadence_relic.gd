class_name ArcCadenceRelic
extends Relic
## Every Nth shot arrives charged to 1.0.


var _shots := 0


func id() -> StringName:
	return &"arc_cadence"


func title() -> String:
	return "Arc Cadence"


func blurb() -> String:
	return "Every Nth shot arrives live-charged."


func on_shot(shot: Shot) -> void:
	_shots += 1
	if _shots < maxi(3, roundi(10.0 / (1.0 + 0.35 * float(stacks - 1)))):
		return
	_shots = 0
	shot.state[&"charge"] = 1.0


func tier() -> StringName:
	return &"uncommon"
