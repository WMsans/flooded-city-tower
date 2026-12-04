extends Borrow
## Rocket: its exhaust (a short, hot WindCone out of its back) heats and shoves what is behind; glued to fuel it
## burns longer.

const FUEL_LASTS := 2.5 ## times as long

var _base := -1.0


func _init() -> void:
	mouth = Vector3.ZERO # glued only


func tick(s: Dictionary, _span: float) -> void:
	if _base < 0.0:
		_base = device.durability
	device.durability = _base * (FUEL_LASTS if s.get("material", -1) == Mat.FUEL else 1.0)
