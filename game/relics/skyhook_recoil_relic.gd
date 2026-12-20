class_name SkyhookRecoilRelic
extends Relic
## Spraying down while airborne rockets the builder upward, but hard landings hurt more.

const DOWN_PITCH := -45.0 ## degrees below horizontal that counts as spraying downward


func id() -> StringName:
	return &"skyhook_recoil"


func title() -> String:
	return "Skyhook Recoil"


func blurb() -> String:
	return "Spray downward mid-air to rocket-fly—harder falls."


func tier() -> StringName:
	return &"chaotic"


func on_shot(shot: Shot) -> void:
	if sprayer == null or sprayer.player == null or sprayer.player.camera == null:
		return
	var player := sprayer.player
	if player.state != Player.WALK or player.is_on_floor():
		return
	var aim := -player.camera.global_basis.z.normalized()
	var pitch := rad_to_deg(asin(clampf(aim.y, -1.0, 1.0)))
	if pitch >= DOWN_PITCH:
		return
	shot.recoil *= 4.0 + 1.5 * float(stacks - 1)


func on_land(material: int, _impact_speed: float, _built: bool) -> float:
	if MatRules.fall_tier(material) >= MatRules.HARD:
		return 1.0 + 0.30 * float(stacks)
	return 1.0
