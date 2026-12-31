class_name RubberBumperToy
extends ToyProp
## Buoyant rubber bumper pad: cushions falls, launches players higher when charged, and insulates against shock.

const GROUP := &"rubber_toy"
const CHARGE_LIFE := 20.0 ## seconds a pad stays energized
const PROX_EVERY := 0.5 ## seconds between 2 Hz charged-floor checks

@export var tilt_deg := 0.0 ## retained until Task 5 removes toy_props.gd assignment

var _charge_left := 0.0
var _prox_clock := 0.0

@onready var charged_sparks: GPUParticles3D = get_node_or_null(^"Vfx/ChargedSparks") as GPUParticles3D


func charge(duration := CHARGE_LIFE) -> void:
	if proxy_mode or depleted:
		return
	_charge_left = maxf(_charge_left, duration)
	if charged_sparks != null:
		charged_sparks.emitting = _charge_left > 0.0


func is_charged() -> bool:
	return _charge_left > 0.0 and not proxy_mode and not depleted


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	if charged_sparks != null:
		charged_sparks.emitting = is_charged()


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	if float(st.get(&"charge", st.get("charge", 0.0))) >= 0.3:
		charge(CHARGE_LIFE)


func _tick_live(dt: float) -> void:
	_charge_left = maxf(_charge_left - dt, 0.0)
	if charged_sparks != null:
		charged_sparks.emitting = _charge_left > 0.0
	if not _world_ready():
		return
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	if float(city.world.get_chemistry(global_position + Vector3.DOWN * 0.3).get("charge", 0.0)) >= 0.3:
		charge(CHARGE_LIFE)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.RUBBER, "state": {}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
