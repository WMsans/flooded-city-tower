class_name LongReachRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): reach per stack.


func id() -> StringName:
	return &"long_reach"


func title() -> String:
	return "Long Reach"


func blurb() -> String:
	return "The siphon reaches farther."


func color() -> Color:
	return Color(0.4, 0.9, 0.5)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.25, stacks) if stat == Stats.REACH else v
