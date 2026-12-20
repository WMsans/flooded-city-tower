class_name MixCatalystRelic
extends Relic
## Widens and speeds shots by 10% / 12% per distinct tank material per stack.


func id() -> StringName:
	return &"mix_catalyst"


func title() -> String:
	return "Mix Catalyst"


func blurb() -> String:
	return "More materials in tank = bigger, faster spray."


func modify(stat: StringName, v: float) -> float:
	var k := sprayer.tank.held.size() if sprayer != null else 0
	if k <= 0:
		return v
	if stat == Stats.SHOT_RADIUS:
		return v * (1.0 + 0.10 * stacks * k)
	if stat == Stats.FIRE_RATE:
		return v * (1.0 + 0.12 * stacks * k)
	return v


func tier() -> StringName:
	return &"uncommon"
