class_name JetRelic
extends Relic
## Rare geometry relic: fires a flat high-velocity beam with fierce recoil, or fuses with Mortar into a cannonball.


func id() -> StringName:
	return &"jet"


func title() -> String:
	return "Jet"


func blurb() -> String:
	return "High-velocity beam with fierce recoil."


func tier() -> StringName:
	return &"rare"


func on_shot(shot: Shot) -> void:
	if shot.trajectory == &"mortar":
		shot.trajectory = &"cannonball"
		shot.speed = 30.0
		shot.gravity = 6.0
		shot.recoil *= 0.8 * (2.5 + 0.6 * (stacks - 1)) # 4.0x with Mortar at 1 stack, independent of pickup order
	else:
		shot.trajectory = &"jet"
		shot.speed *= 1.8 + 0.3 * (stacks - 1)
		shot.gravity *= 0.25
		shot.cooldown /= 1.8
		shot.recoil *= 2.5 + 0.6 * (stacks - 1)
