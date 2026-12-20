class_name SalvoPumpRelic
extends Relic
## Every Nth siphon pulse doubles the tank units gained.

var _pulses := 0


func id() -> StringName:
	return &"salvo_pump"


func title() -> String:
	return "Salvo Pump"


func blurb() -> String:
	return "Every Nth siphon pulse yields double."


func on_siphon(pulse: Dictionary) -> void:
	_pulses += 1
	if _pulses < maxi(2, 7 - stacks):
		return
	_pulses = 0
	if sprayer == null:
		return
	var gained: Dictionary = pulse.get("gained", {})
	var added := 0
	for m: int in gained:
		var units := int(gained[m])
		if units > 0:
			var extra := sprayer.tank.fill(m, sprayer.tank.state_of(m), units)
			gained[m] = units + extra
			added += extra
	if added > 0:
		sprayer.changed.emit()
