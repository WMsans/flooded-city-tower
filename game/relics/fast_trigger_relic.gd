class_name FastTriggerRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): fire_rate per stack.


func id() -> StringName:
	return &"fast_trigger"


func title() -> String:
	return "Fast Trigger"


func blurb() -> String:
	return "The sprayer fires faster."


func color() -> Color:
	return Color(0.9, 0.3, 0.3)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.25, stacks) if stat == Stats.FIRE_RATE else v
