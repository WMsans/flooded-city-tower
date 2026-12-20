class_name HeavyShotRelic
extends Relic
## Grows the shot radius by 18% per stack.


func id() -> StringName:
	return &"heavy_shot"


func title() -> String:
	return "Heavy Shot"


func blurb() -> String:
	return "Sprays larger building mass."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.18 * stacks) if stat == Stats.SHOT_RADIUS else v
