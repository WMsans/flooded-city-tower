class_name Landmark
extends Node3D
## One live elemental landmark: an unbreakable core that keeps the voxels round it live until the flood covers it.

const CORE := 0.7 ## radius of the foundation-material core
const LIVE := 2.0 ## radius it keeps live
const EVERY := 1.0 ## seconds between stamps
const REPLENISH_EVERY := 8.0 ## seconds between coal collar replenishments
const FLAME_RADIUS := 1.0 ## radius of the live flame stamp
const COLLAR_RADIUS := 0.95 ## radius of the replenishing char collar
const SOURCES := {
	&"boiler": {"temperature": 900.0, "fire_strength": 1.0},
	&"cryo": {"frost": 1.0, "temperature": -40.0},
	&"mast": {"charge": 1.0},
	&"embers": {"temperature": 500.0, "fire_strength": 0.6},
}

var city: CityWorld
var kind: StringName
## Whether it still gives anything: once the flood is over its top it never does again.
var alive := true:
	get:
		if alive and city.flood.level > global_position.y + CORE:
			alive = false
		return alive

var _clock := 0.0
var _replenish_clock := 0.0


func _ready() -> void:
	city.world.build_sphere(global_position, CORE, Mat.FOUNDATION)
	if kind == &"boiler" or kind == &"embers":
		_replenish_coals()


## Rebuilds the burning char collar around the unbreakable foundation core.
func _replenish_coals() -> void:
	city.world.build_sphere(global_position + Vector3.UP * 0.35, COLLAR_RADIUS, Mat.CHAR)
	city.world.build_sphere(global_position, CORE, Mat.FOUNDATION)
	_replenish_clock = REPLENISH_EVERY


## The state it gives.
func source() -> Dictionary:
	return SOURCES[kind]


func _physics_process(dt: float) -> void:
	if not alive:
		set_physics_process(false)
		return
	_clock -= dt
	if _clock <= 0.0:
		_clock = EVERY
		var stamp := source().duplicate()
		stamp.erase("fire_strength") # heat, no flame: one flame on a char island crawls through the whole of it
		city.world.add_element_sphere(global_position, LIVE, stamp, EVERY * 1.2)
		if kind == &"boiler" or kind == &"embers":
			var flame := source()
			city.world.add_element_sphere(global_position, FLAME_RADIUS,
				{"temperature": flame.temperature, "fire_strength": flame.fire_strength}, EVERY * 1.2)
	if kind == &"boiler" or kind == &"embers":
		_replenish_clock -= dt
		if _replenish_clock <= 0.0:
			_replenish_clock = REPLENISH_EVERY
			_replenish_coals()
