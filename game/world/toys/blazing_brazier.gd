class_name BlazingBrazier
extends ToyProp
## Charcoal brazier: replenishing unbreakable foundation bowl and burning char coals that give 700 C fire scoops.

const BOWL_RADIUS := 0.55
const COAL_RADIUS := 0.65
const COAL_HEIGHT := 0.45
const FLAME_RADIUS := 1.0
const FLAME_LIFETIME := 1.5
const FLAME_RATE := 20.0
const STAMP_EVERY := 1.0
const REPLENISH_EVERY := 8.0

var _flame_clock := 0.0
var _replenish_clock := 0.0


func _stamp_world() -> void:
	if not _world_ready():
		return
	city.world.build_sphere(global_position, BOWL_RADIUS, Mat.FOUNDATION)
	city.world.build_sphere(global_position + Vector3.UP * COAL_HEIGHT, COAL_RADIUS, Mat.CHAR)
	_stamp_flame()
	_flame_clock = STAMP_EVERY
	_replenish_clock = REPLENISH_EVERY


func _stamp_flame() -> void:
	city.world.add_element_sphere(global_position + Vector3.UP * COAL_HEIGHT, FLAME_RADIUS,
		{"temperature": 700.0, "fire_strength": 0.9}, FLAME_LIFETIME, FLAME_RATE)


func _tick_live(dt: float) -> void:
	if not _world_ready():
		return
	_flame_clock -= dt
	if _flame_clock <= 0.0:
		_flame_clock = STAMP_EVERY
		_stamp_flame()
	_replenish_clock -= dt
	if _replenish_clock <= 0.0:
		_replenish_clock = REPLENISH_EVERY
		city.world.build_sphere(global_position + Vector3.UP * COAL_HEIGHT, COAL_RADIUS, Mat.CHAR)


func _clear_world() -> void:
	if _world_ready():
		city.world.dig_sphere(global_position + Vector3.UP * 1.0, 1.0, 255)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.CHAR, "state": {"temperature": 700.0, "fire_strength": 0.95}, "amount": scoop_amount}


func _uses_density_check() -> bool:
	return false


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
