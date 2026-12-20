class_name ThermalSiphonRelic
extends Relic
## Siphoning hot, frosted or charged matter boosts fire rate for 6 s plus 3 s a stack.


const HOT := 200.0
const LIVE := 0.5
const DURATION := 6.0
const STACK_SECONDS := 3.0


var _timer := 0.0


func id() -> StringName:
	return &"thermal_siphon"


func title() -> String:
	return "Thermal Siphon"


func blurb() -> String:
	return "Siphoning live elements supercharges spray."


func on_siphon(pulse: Dictionary) -> void:
	if _pulse_live(pulse):
		_timer = DURATION + STACK_SECONDS * float(stacks - 1)


func on_tick(dt: float) -> void:
	_timer = maxf(_timer - dt, 0.0)


func modify(stat: StringName, v: float) -> float:
	if _timer <= 0.0:
		return v
	if stat == Stats.FIRE_RATE:
		return v * 1.3
	if stat == Stats.REACH:
		return v * 1.2
	return v


func _pulse_live(pulse: Dictionary) -> bool:
	if sprayer == null:
		return false
	var gained: Dictionary = pulse.get("gained", {})
	for m: int in gained:
		if int(gained[m]) > 0 and _live(sprayer.tank.state_of(m)):
			return true
	var player := sprayer.player
	if player == null or player.city == null:
		return false
	var at: Vector3 = pulse.get("point", Vector3.ZERO)
	var world := player.city.world
	for off: Vector3 in [Vector3.ZERO, Vector3.UP * 0.25, Vector3.DOWN * 0.25,
			Vector3.LEFT * 0.25, Vector3.RIGHT * 0.25, Vector3.FORWARD * 0.25, Vector3.BACK * 0.25]:
		if _live(world.get_chemistry(at + off)):
			return true
	return false


func _live(st: Dictionary) -> bool:
	return float(st.get(&"temperature", 20.0)) > HOT \
		or float(st.get(&"frost", 0.0)) > LIVE \
		or float(st.get(&"charge", 0.0)) > LIVE


func tier() -> StringName:
	return &"uncommon"
