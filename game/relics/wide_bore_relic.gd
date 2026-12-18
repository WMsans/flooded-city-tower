class_name WideBoreRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): dig_radius per stack.


func id() -> StringName:
	return &"wide_bore"


func title() -> String:
	return "Wide Bore"


func blurb() -> String:
	return "The siphon digs a wider ball."


func color() -> Color:
	return Color(0.9, 0.6, 0.2)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.15, stacks) if stat == Stats.DIG_RADIUS else v
