class_name AlchemistPressRelic
extends Relic
## Rare alchemy relic: turns part of H1 soft debris into Foam, and every Nth pulse condenses Rubber or Fuel/Oil.


const FOAM_RATIO := 0.15
const FOAM_STACK_STEP := 0.10
const FOAM_CAP := 0.50
const PULSE_BASE := 12.0
const PULSE_STACK_STEP := 0.4
const HOT := 200.0
const LIVE := 0.3

var _pulses := 0


func id() -> StringName:
	return &"alchemist_press"


func title() -> String:
	return "Alchemist's Press"


func blurb() -> String:
	return "Transmutes soft rubble into Foam, Rubber, or Oil."


func tier() -> StringName:
	return &"rare"


func on_siphon(pulse: Dictionary) -> void:
	if sprayer == null:
		return
	var gained: Dictionary = pulse.get("gained", {})
	var removed: Dictionary = pulse.get("removed", {})
	var kind := _condense_kind(gained, removed)
	var ratio := minf(FOAM_CAP, FOAM_RATIO + FOAM_STACK_STEP * float(stacks - 1))
	var conversions: Array[Dictionary] = []
	for m: int in gained:
		if not _soft(m):
			continue
		var units := int(gained[m])
		var amount := mini(floori(float(units) * ratio), sprayer.tank.amount_of(m))
		if amount > 0:
			conversions.append({"mat": m, "amount": amount, "state": sprayer.tank.state_of(m).duplicate()})
	var changed := false
	for c: Dictionary in conversions:
		var m := int(c.mat)
		var amount := int(c.amount)
		var took := sprayer.tank.take(m, amount)
		if took <= 0:
			continue
		var added := sprayer.tank.fill(Mat.FOAM, c.state, took)
		if added > 0:
			gained[m] = int(gained[m]) - took
			gained[Mat.FOAM] = int(gained.get(Mat.FOAM, 0)) + added
			changed = true
	_pulses += 1
	var interval := maxi(1, roundi(PULSE_BASE / (1.0 + PULSE_STACK_STEP * float(stacks - 1))))
	if _pulses >= interval:
		_pulses = 0
		if kind >= 0:
			var added := sprayer.tank.fill(kind, {}, 1)
			if added > 0:
				gained[kind] = int(gained.get(kind, 0)) + added
				changed = true
	if changed:
		sprayer.changed.emit()


func _soft(m: int) -> bool:
	return m != Mat.FOAM and is_equal_approx(MatRules.fall_tier(m), MatRules.SOFT)


func _condense_kind(gained: Dictionary, removed: Dictionary) -> int:
	if _hot_charred(gained, removed):
		return Mat.FUEL
	if _wet_cold(gained, removed):
		return Mat.RUBBER
	return -1


func _hot_charred(gained: Dictionary, removed: Dictionary) -> bool:
	if removed.has(Mat.CHAR) or gained.has(Mat.CHAR):
		return true
	for m: int in gained:
		if int(gained[m]) > 0:
			var st := sprayer.tank.state_of(m)
			if float(st.get(&"temperature", 20.0)) > HOT or float(st.get(&"fire_strength", 0.0)) >= LIVE:
				return true
	return false


func _wet_cold(gained: Dictionary, removed: Dictionary) -> bool:
	for m: int in [Mat.WATER, Mat.SNOW, Mat.ICE]:
		if removed.has(m):
			return true
	for m: int in gained:
		if int(gained[m]) > 0:
			if m in [Mat.WATER, Mat.SNOW, Mat.ICE]:
				return true
			var st := sprayer.tank.state_of(m)
			if float(st.get(&"wetness", 0.0)) >= LIVE or float(st.get(&"frost", 0.0)) >= LIVE \
					or float(st.get(&"temperature", 20.0)) <= 0.0:
				return true
	return false
