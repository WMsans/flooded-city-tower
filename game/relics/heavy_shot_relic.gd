class_name HeavyShotRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): shot_radius per stack.


func id() -> StringName:
	return &"heavy_shot"


func title() -> String:
	return "Heavy Shot"


func blurb() -> String:
	return "Shots are wider."


func color() -> Color:
	return Color(0.6, 0.4, 0.9)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.15, stacks) if stat == Stats.SHOT_RADIUS else v
