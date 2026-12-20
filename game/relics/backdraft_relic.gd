class_name BackdraftRelic
extends Relic
## Strengthens spray recoil by 35% per stack.


func id() -> StringName:
	return &"backdraft"


func title() -> String:
	return "Backdraft"


func blurb() -> String:
	return "Stronger spray recoil thrust."


func modify(stat: StringName, v: float) -> float:
	return v * (1.0 + 0.35 * stacks) if stat == Stats.RECOIL else v
