class_name IntakeRelic
extends Relic
## PLACEHOLDER (the creator designs the real pool): carve_hardness per stack.


func id() -> StringName:
	return &"intake"


func title() -> String:
	return "Intake"


func blurb() -> String:
	return "The siphon carves one hardness tier harder."


func color() -> Color:
	return Color(1.0, 0.55, 0.1)

func weight() -> float:
	return 0.5 # guaranteed copies are placed, so random rolls see it half as often


func modify(stat: StringName, v: float) -> float:
	return v + float(stacks) if stat == Stats.CARVE_HARDNESS else v
