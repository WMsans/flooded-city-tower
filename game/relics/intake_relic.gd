class_name IntakeRelic
extends Relic
## Carves harder materials, overflowing stacks past five into a wider dig radius.


func id() -> StringName:
	return &"intake"


func title() -> String:
	return "Intake"


func blurb() -> String:
	return "Carve harder materials (+1 tier)."


func weight() -> float:
	return 0.5 # guaranteed copies are placed, so random rolls see it half as often


func modify(stat: StringName, v: float) -> float:
	if stat == Stats.CARVE_HARDNESS:
		return minf(v + float(stacks), 5.0)
	if stat == Stats.DIG_RADIUS:
		return v * (1.0 + 0.20 * maxf(float(stacks - 5), 0.0))
	return v
