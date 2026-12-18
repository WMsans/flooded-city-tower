class_name DeepTankRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): tank_capacity per stack.


func id() -> StringName:
	return &"deep_tank"


func title() -> String:
	return "Deep Tank"


func blurb() -> String:
	return "The tank holds twice as much."


func color() -> Color:
	return Color(0.2, 0.8, 0.9)


func modify(stat: StringName, v: float) -> float:
	return v * pow(2.0, stacks) if stat == Stats.TANK_CAPACITY else v
