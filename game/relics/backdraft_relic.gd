class_name BackdraftRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): recoil per stack.


func id() -> StringName:
	return &"backdraft"


func title() -> String:
	return "Backdraft"


func blurb() -> String:
	return "Spraying pushes you harder."


func color() -> Color:
	return Color(0.9, 0.5, 0.7)


func modify(stat: StringName, v: float) -> float:
	return v * pow(1.3, stacks) if stat == Stats.RECOIL else v
