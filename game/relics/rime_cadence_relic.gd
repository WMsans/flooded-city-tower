class_name RimeCadenceRelic
extends Relic
## Every Nth shot arrives at frost 1.0 and -20 C.


var _shots := 0


func id() -> StringName:
	return &"rime_cadence"


func title() -> String:
	return "Rime Cadence"


func blurb() -> String:
	return "Every Nth shot arrives deeply frosted."


func on_shot(shot: Shot) -> void:
	_shots += 1
	if _shots < maxi(2, roundi(8.0 / (1.0 + 0.35 * float(stacks - 1)))):
		return
	_shots = 0
	shot.state[&"frost"] = 1.0
	shot.state[&"temperature"] = -20.0


func tier() -> StringName:
	return &"uncommon"
