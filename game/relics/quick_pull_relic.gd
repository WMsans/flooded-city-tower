class_name QuickPullRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): dig_rate per stack.


func id() -> StringName:
	return &"quick_pull"


func title() -> String:
	return "Quick Pull"


func blurb() -> String:
	return "The siphon pulses faster."


func color() -> Color:
	return Color(0.9, 0.9, 0.3)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.25, stacks) if stat == Stats.DIG_RATE else v
