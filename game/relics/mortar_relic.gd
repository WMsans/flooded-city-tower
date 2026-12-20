class_name MortarRelic
extends Relic
## Rare geometry relic: lobs massive artillery globs, or fuses with Jet into a cannonball.


func id() -> StringName:
	return &"mortar"


func title() -> String:
	return "Mortar"


func blurb() -> String:
	return "Fires massive lobbed artillery globs."


func color() -> Color:
	return Color(0.7, 0.5, 0.3)


func on_shot(shot: Shot) -> void:
	shot.radius *= 2.0 + 0.35 * (stacks - 1)
	shot.cost *= 4
	shot.cooldown = 0.55
	if shot.trajectory == &"jet":
		shot.trajectory = &"cannonball"
		shot.speed = 30.0
		shot.gravity = 6.0
		shot.recoil *= 1.6 # combines with Jet's 2.5x for 4.0x base recoil
	else:
		shot.trajectory = &"mortar"
		shot.speed = 14.0
		shot.gravity = 18.0
		shot.recoil *= 2.0
