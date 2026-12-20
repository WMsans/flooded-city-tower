class_name EmberCadenceRelic
extends Relic
## Every Nth shot arrives at 750 C with fire_strength 1.0.


var _shots := 0


func id() -> StringName:
	return &"ember_cadence"


func title() -> String:
	return "Ember Cadence"


func blurb() -> String:
	return "Every Nth shot arrives superheated and burning."


func on_shot(shot: Shot) -> void:
	_shots += 1
	if _shots < maxi(2, roundi(8.0 / (1.0 + 0.35 * float(stacks - 1)))):
		return
	_shots = 0
	shot.state[&"temperature"] = 750.0
	shot.state[&"fire_strength"] = 1.0


func tier() -> StringName:
	return &"uncommon"
