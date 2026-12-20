class_name SiphonMomentumRelic
extends Relic
## Continuous siphoning ramps dig radius and fire rate by 5% a second, decaying over 3 s idle.


const BUILD_PER_SECOND := 0.05
const MAX_BOOST := 0.5
const DECAY_SECONDS := 3.0


var _boost := 0.0


func id() -> StringName:
	return &"siphon_momentum"


func title() -> String:
	return "Siphon Momentum"


func blurb() -> String:
	return "Sustained digging ramps speed and bore size."


func on_tick(dt: float) -> void:
	var cap := MAX_BOOST * float(stacks)
	if sprayer != null and sprayer.siphoning:
		_boost = minf(_boost + BUILD_PER_SECOND * dt, cap)
	elif _boost > 0.0:
		_boost = maxf(_boost - cap / DECAY_SECONDS * dt, 0.0)


func modify(stat: StringName, v: float) -> float:
	if _boost <= 0.0:
		return v
	if stat == Stats.DIG_RADIUS or stat == Stats.FIRE_RATE:
		return v * (1.0 + _boost)
	return v


func tier() -> StringName:
	return &"uncommon"
