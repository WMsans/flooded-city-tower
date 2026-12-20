class_name OverpressureRelic
extends Relic
## Huge fast builds with violent kickback: radius and fire rate grow linearly, recoil exponentially.


func id() -> StringName:
	return &"overpressure"


func title() -> String:
	return "Overpressure"


func blurb() -> String:
	return "Huge fast builds—with violent kickback."


func tier() -> StringName:
	return &"chaotic"


func modify(stat: StringName, v: float) -> float:
	if stat == Stats.SHOT_RADIUS:
		return v * (1.6 + 0.3 * float(stacks - 1))
	if stat == Stats.FIRE_RATE:
		return v * (1.4 + 0.2 * float(stacks - 1))
	if stat == Stats.RECOIL:
		return v * pow(2.8, stacks)
	return v
