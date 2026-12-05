class_name Magnet
extends Node
## Charged steel is a magnet: a steel piece charged at least PULL pulls loose steel pieces within REACH toward it, and
## lets go when its charge drops. Never anything in a build with the Core.

const PULL := 0.5
const REACH := 4.0
const STRENGTH := 300.0 ## m/s^2 at a metre, at full charge; falls with the square of the distance
const MOST := 40.0 ## m/s^2
const EVERY := 0.1

var city: CityWorld
var _clock := 0.0
var _pulls: Array = [] ## [magnet part, pulled body, strength 0..1], refreshed every EVERY
var _steel: Array = [] ## steel pieces, noted as they are made (untyped: some are freed before they are dropped)


func _ready() -> void:
	city.bridge.part_made.connect(func(p: RigidBody3D, f: RefCounted) -> void:
		if is_steel(f as VoxelFragment):
			_steel.append(p))


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock <= 0.0:
		_clock = EVERY
		_find()
	for e: Array in _pulls:
		if not is_instance_valid(e[0]) or not is_instance_valid(e[1]):
			continue
		var m: RigidBody3D = e[0]
		var b: RigidBody3D = e[1]
		var to := m.global_position - b.global_position
		var d := maxf(to.length(), 1.0)
		b.sleeping = false
		b.apply_central_force(to.normalized() * minf(STRENGTH * e[2] / (d * d), MOST) * b.mass)


static func is_steel(f: VoxelFragment) -> bool:
	var m := f.get_materials()
	var total := 0.0
	for k in m:
		total += m[k]
	return total > 0.0 and (m.get(Mat.STEEL, 0.0) + m.get(Mat.RUSTED_STEEL, 0.0)) / total > 0.5


func _find() -> void:
	_pulls.clear()
	var steel: Array[RigidBody3D] = []
	for p: Variant in _steel:
		if is_instance_valid(p) and city.bridge.fragment_of(p) != null:
			steel.append(p)
	_steel = steel.duplicate()
	for m in steel:
		var q: float = (city.bridge.fragment_of(m) as VoxelFragment).get_charge()
		if q < PULL:
			continue
		for p in steel:
			if p == m or p.global_position.distance_to(m.global_position) > REACH or city.bonds.is_anchored(p):
				continue
			var b := city.bonds.body_of(p)
			if b == null or b.freeze or b == city.bonds.body_of(m) or city.bonds.build_has_meta(p, &"tk_unliftable"):
				continue
			_pulls.append([m, b, q])
