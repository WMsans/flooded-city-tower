class_name DeepTankRelic
extends Relic
## Doubles tank capacity per stack.


func id() -> StringName:
	return &"deep_tank"


func title() -> String:
	return "Deep Tank"


func blurb() -> String:
	return "Doubles tank capacity."


func modify(stat: StringName, v: float) -> float:
	return v * pow(2.0, stacks) if stat == Stats.TANK_CAPACITY else v
