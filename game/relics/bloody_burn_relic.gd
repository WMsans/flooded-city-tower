class_name BloodyBurnRelic
extends Relic
## Starter-only relic: restores 10 HP every minute while injured, never clears exposure.


const HEAL_AMOUNT := 10.0
const INTERVAL := 60.0
const COLOR := Color(0.95, 0.32, 0.22)


var _clock := 0.0


func id() -> StringName:
	return &"bloody_burn"


func title() -> String:
	return "Bloody Burn"


func blurb() -> String:
	return "Restores 10 HP every minute."


func tier() -> StringName:
	return &"common"


func color() -> Color:
	return COLOR


func weight() -> float:
	return 0.0


func on_tick(dt: float) -> void:
	if sprayer == null or sprayer.player == null:
		_clock = 0.0
		return
	var p := sprayer.player
	if p.state == Player.DEAD or p.health >= Player.MAX_HEALTH:
		_clock = 0.0
		return
	_clock += dt
	while _clock >= INTERVAL:
		_clock -= INTERVAL
		p.heal(HEAL_AMOUNT * stacks)
