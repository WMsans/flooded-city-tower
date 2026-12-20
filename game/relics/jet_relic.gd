class_name JetRelic
extends Relic
## Rare geometry relic: fires a flat high-velocity beam with fierce recoil, or fuses with Mortar into a cannonball.


func id() -> StringName:
	return &"jet"


func title() -> String:
	return "Jet"


func blurb() -> String:
	return "High-velocity beam with fierce recoil."


func color() -> Color:
	return Color(0.3, 0.7, 1.0)


func on_shot(shot: Shot) -> void:
	if shot.trajectory == &"mortar":
		shot.trajectory = &"cannonball"
		shot.speed = 30.0
		shot.gravity = 6.0
		shot.recoil *= 2.0 + 0.6 * (stacks - 1) # combines with Mortar's 2.0x for 4.0x base recoil at 1 stack
	else:
		shot.trajectory = &"jet"
		shot.speed *= 1.8 + 0.3 * (stacks - 1)
		shot.gravity *= 0.25
		shot.cooldown /= 1.8
		shot.recoil *= 2.5 + 0.6 * (stacks - 1)
