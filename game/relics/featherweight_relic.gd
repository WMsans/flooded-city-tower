class_name FeatherweightRelic
extends Relic
## Hyperbolic chance for a shot to cost zero tank units.

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func id() -> StringName:
	return &"featherweight"


func title() -> String:
	return "Featherweight"


func blurb() -> String:
	return "Chance for shots to cost zero tank."


func on_shot(shot: Shot) -> void:
	var rng: RandomNumberGenerator = sprayer._rng if sprayer != null else _rng
	if rng.randf() < 1.0 - 1.0 / (1.0 + 0.18 * stacks):
		shot.cost = 0
