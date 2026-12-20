class_name Landmark
extends Node3D
## One live elemental landmark: an unbreakable core that keeps the voxels round it live until the flood covers it.

const CORE := 0.7 ## radius of the foundation-material core
const LIVE := 2.0 ## radius it keeps live
const EVERY := 1.0 ## seconds between stamps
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


func _ready() -> void:
	city.world.build_sphere(global_position, CORE, Mat.FOUNDATION)
	if kind == &"boiler":
		_lay_fuel()


## A fuel drum and a shallow unlit oil pool on the deck beside a ship's boiler, clear of its live heat.
func _lay_fuel() -> void:
	var drum := fuel_spot(city.generator, global_position, 0.0)
	var pool := fuel_spot(city.generator, global_position, -PI * 0.5)
	if drum.is_finite():
		city.world.build_cylinder(Transform3D(Basis(), drum + Vector3(0, 0.65, 0)), 0.45, 0.6, Mat.FUEL, true)
	if pool.is_finite():
		city.world.build_cylinder(Transform3D(Basis(), pool + Vector3(0, 0.25, 0)), 1.15, 0.2, Mat.FUEL, true)
		city.world.add_element_sphere(pool + Vector3(0, 0.4, 0), 1.2, {"oil": 1.0}, 0.2, 20.0)


## A clear deck surface 4.5-7 m from `origin` in the general direction of `base_angle`, or Vector3.INF.
static func fuel_spot(g: CityTerrainGenerator, origin: Vector3, base_angle: float) -> Vector3:
	for r: float in [4.5, 5.2, 6.0, 7.0]:
		for k in 8:
			var ang := base_angle + k * TAU / 8.0
			var x := origin.x + cos(ang) * r
			var z := origin.z + sin(ang) * r
			var y := origin.y + 1.5
			while y >= origin.y - 6.0:
				if g.is_solid(Vector3(x, y, z)):
					if not g.is_solid(Vector3(x, y + 1.0, z)) and not g.is_solid(Vector3(x, y + 2.0, z)):
						return Vector3(x, y, z)
					break
				y -= 0.5
	return Vector3.INF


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
