class_name QuickPullRelic
extends Relic
## Speeds up the siphon pulse rate by 25% per stack.


func id() -> StringName:
	return &"quick_pull"


func title() -> String:
	return "Quick Pull"


func blurb() -> String:
	return "Faster siphon pulse rate."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.25 * stacks) if stat == Stats.DIG_RATE else v
