class_name WideBoreRelic
extends Relic
## Widens the siphon dig radius by 20% per stack.


func id() -> StringName:
	return &"wide_bore"


func title() -> String:
	return "Wide Bore"


func blurb() -> String:
	return "Carves wider siphon craters."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.20 * stacks) if stat == Stats.DIG_RADIUS else v
