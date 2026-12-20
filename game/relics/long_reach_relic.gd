class_name LongReachRelic
extends Relic
## Extends siphon and spray reach by 25% per stack.


func id() -> StringName:
	return &"long_reach"


func title() -> String:
	return "Long Reach"


func blurb() -> String:
	return "Siphon and spray from further away."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.25 * stacks) if stat == Stats.REACH else v
