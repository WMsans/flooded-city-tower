class_name FastTriggerRelic
extends Relic
## Speeds up the spray cadence by 25% per stack.


func id() -> StringName:
	return &"fast_trigger"


func title() -> String:
	return "Fast Trigger"


func blurb() -> String:
	return "Faster spray cadence."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.25 * stacks) if stat == Stats.FIRE_RATE else v
