class_name AltitudeAmpRelic
extends Relic
## Raises reach and shot speed with height above the flood, full at 80 m.


const FULL_HEIGHT := 80.0


func id() -> StringName:
	return &"altitude_amp"


func title() -> String:
	return "Altitude Amplifier"


func blurb() -> String:
	return "Higher altitude boosts reach and shot speed."


func modify(stat: StringName, v: float) -> float:
	if stat != Stats.REACH and stat != Stats.SHOT_SPEED:
		return v
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return v
	var height := sprayer.player.global_position.y - sprayer.player.city.flood.level
	var t := clampf(height / FULL_HEIGHT, 0.0, 1.0)
	if t <= 0.0:
		return v
	var full := 0.5 + 0.35 * float(stacks - 1)
	return v * (1.0 + full * t)


func tier() -> StringName:
	return &"uncommon"
