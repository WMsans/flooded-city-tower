class_name SparkBoxToy
extends ToyProp
## Spark box: a steel battery core crackling with periodic electric charge, giving charged RUBBLE scoops.

const CORE_RADIUS := 0.65
const CHARGE_RADIUS := 1.2
const STAMP_EVERY := 0.6


var _charge_clock := 0.0


func _stamp_world() -> void:
	if not _world_ready():
		return
	city.world.build_sphere(global_position + Vector3.UP * 0.45, CORE_RADIUS, Mat.STEEL)
	_stamp_charge()
	_charge_clock = STAMP_EVERY


func _stamp_charge() -> void:
	city.world.add_element_sphere(global_position + Vector3.UP * 0.45, CHARGE_RADIUS,
		{"charge": 1.0}, 0.8, 20.0)


func _tick_live(dt: float) -> void:
	if not _world_ready():
		return
	_charge_clock -= dt
	if _charge_clock <= 0.0:
		_charge_clock = STAMP_EVERY
		_stamp_charge()


func _clear_world() -> void:
	if _world_ready():
		city.world.dig_sphere(global_position + Vector3(0, 0.95, 0), 0.95, 255)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.RUBBLE, "state": {"charge": 1.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
