class_name CryoTankToy
extends ToyProp
## Cryo tank: a snow-ice core breathing -40 C frost mist, giving cold SNOW scoops.

const CORE_RADIUS := 0.75
const FROST_RADIUS := 1.2
const STAMP_EVERY := 1.0


var _frost_clock := 0.0


func _stamp_world() -> void:
	if not _world_ready():
		return
	city.world.build_sphere(global_position + Vector3.UP * 0.45, CORE_RADIUS, Mat.SNOW)
	_stamp_frost()
	_frost_clock = STAMP_EVERY


func _stamp_frost() -> void:
	city.world.add_element_sphere(global_position + Vector3.UP * 0.45, FROST_RADIUS,
		{"frost": 1.0, "temperature": -40.0}, 1.4, 20.0)


func _tick_live(dt: float) -> void:
	if not _world_ready():
		return
	_frost_clock -= dt
	if _frost_clock <= 0.0:
		_frost_clock = STAMP_EVERY
		_stamp_frost()


func _clear_world() -> void:
	if _world_ready():
		city.world.dig_sphere(global_position + Vector3(0, 0.95, 0), 0.95, 255)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.SNOW, "state": {"frost": 1.0, "temperature": -40.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
