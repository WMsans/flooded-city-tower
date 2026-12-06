class_name Buoyancy
extends Node
## The flood holds things up: each part in the water is lifted by the water it displaces, pushed back upright as a
## floating hull is, and slowed by it. Nothing that holds the Core up gets either: the Core is infinitely heavy to everything but the tower and
## terrain. A part's volume is its voxels' for a torn piece, its collision box's for anything else.

const DENSITY := 1000.0 ## kg/m3
const DRAG := 200.0 ## N per (m/s) per m3 under water, along the water: a hull slides
const HEAVE_DRAG := 4000.0 ## the same, up and down: about half of critical for a slab, so bobbing dies within a swell or two
const SPIN_DRAG := 300.0 ## the same, turning

@export var city: CityWorld

var last_usec := 0 ## what the last physics frame cost, for the benchmark and the test

var _local := {} ## part -> [local AABB, volume]: refreshed when a piece changes
var _level := NAN ## the flood's level last frame: a change wakes everything
var _frame := 0
var _slices: Array = [] ## this round's [[part, body], ...] per slice

const SLICES := 5 ## a body is updated every fifth physics frame (12 Hz); its force holds in between


func _ready() -> void:
	city.ready.connect(func() -> void: # the city's own parts are ready after this node
		city.bridge.part_made.connect(func(p: RigidBody3D, _f: RefCounted) -> void: _local.erase(p))
		city.world.fragment_changed.connect(func(f: RefCounted, _r: Dictionary) -> void: _local.erase(city.bridge.part_of(f))),
		CONNECT_ONE_SHOT)


func _physics_process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var level := city.flood.level
	var risen := level != _level # settled floaters sleep; a moving flood wakes them
	_level = level
	_frame = (_frame + 1) % SLICES
	var lift := DENSITY * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) # N per m3 under water
	var no_lift := {}
	for k in get_tree().get_nodes_in_group(&"core"):
		if k is RigidBody3D:
			no_lift.merge(Support.chain(k, city.bonds))
	if _frame == 0 or risen: # who is in which slice, once a round: a body's parts are always in one slice together
		_slices = []
		for i in SLICES:
			_slices.append([])
		for n in city.parts.get_children():
			var part := n as RigidBody3D
			var body := city.bonds.body_of(part) if part else null
			if body:
				_slices[0 if risen else body.get_instance_id() % SLICES].append([part, body])
	var push := {} # body -> [force, torque about its centre of mass, centre of mass]: this frame's slice only
	var hold := SLICES * get_physics_process_delta_time() # seconds a force is held
	for e: Array in _slices[0 if risen else _frame]:
		if not is_instance_valid(e[0]) or not is_instance_valid(e[1]):
			continue # freed since the round began
		var part: RigidBody3D = e[0]
		var body: RigidBody3D = e[1]
		if body.freeze or (body.sleeping and not risen) or no_lift.has(body) or (body != part and city.bonds.build_has_meta(part, &"tk_unliftable")):
			if not push.has(body):
				push[body] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO] # nothing: clears what it had
			continue
		var xf := city.bonds.get_part_transform(part)
		var shape: Array = _shape_of(part)
		var box: AABB = shape[0]
		var centre := xf * box.get_center()
		var up := xf.basis.y.normalized()
		var reach := absf(up.y) * box.size.y * 0.5 + (1.0 - absf(up.y)) * maxf(box.size.x, box.size.z) * 0.5 # how far it reaches down, tilted
		var under := clampf((level - (centre.y - reach)) / (reach * 2.0), 0.0, 1.0)
		if under <= 0.0:
			if not push.has(body):
				push[body] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
			continue
		var wet: float = shape[1] * under
		var soaked := 0.0 # what soaked-up water weighs: a sponge of foam goes under
		if shape[2] > 0.0:
			var f := city.bridge.fragment_of(part)
			soaked = shape[2] * f.get_wetness() if f else 0.0
		if not push.has(body):
			var com := body.global_position + (body.global_basis * body.center_of_mass if body.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM else (PhysicsServer3D.body_get_direct_state(body.get_rid()).center_of_mass if PhysicsServer3D.body_get_direct_state(body.get_rid()) else Vector3.ZERO))
			push[body] = [Vector3.ZERO, Vector3.ZERO, com]
		var f: Array = push[body]
		var r := centre + Vector3.DOWN * reach * (1.0 - under) - (f[2] as Vector3) # the middle of what is under water
		var ang := body.angular_velocity
		var v := body.linear_velocity + ang.cross(r)
		# Drag is held for a whole slice, so it may at most stop the body in that time: more would throw it back.
		var stop := body.mass / hold
		var drag := Vector3(v.x * DRAG, v.y * HEAVE_DRAG, v.z * DRAG) * wet
		drag = Vector3(signf(drag.x) * minf(absf(drag.x), absf(v.x) * stop), signf(drag.y) * minf(absf(drag.y), absf(v.y) * stop),
			signf(drag.z) * minf(absf(drag.z), absf(v.z) * stop))
		var force := Vector3(0.0, lift * wet - soaked * lift / DENSITY, 0.0) - drag
		f[0] += force
		# A floating hull is pushed back upright: the water under a tilted hull moves to its lower side. Its righting
		# moment is the lift times how far that moves (the metacentric height), here a third of the hull's narrow width.
		var right := lift * wet * minf(box.size.x, box.size.z) / 3.0
		f[1] += r.cross(force) + up.cross(Vector3.UP) * right - ang * SPIN_DRAG * wet
		if risen and f[0] != Vector3.ZERO:
			body.sleeping = false
	for body: RigidBody3D in push:
		body.constant_force = push[body][0] # held until this body's next slice
		body.constant_torque = push[body][1] # taken about the centre of mass, as the engine applies it
	last_usec = Time.get_ticks_usec() - t0


## [local AABB, volume m3, kg of water it holds soaked through] of a part.
func _shape_of(part: RigidBody3D) -> Array:
	if _local.has(part):
		return _local[part]
	var f := city.bridge.fragment_of(part)
	var box := AABB()
	var vol := 0.0
	var holds := 0.0
	if f:
		var m: MeshInstance3D = part.get_node_or_null(^"VoxelMesh")
		box = m.get_aabb() if m else AABB(-Vector3.ONE * 0.5, Vector3.ONE)
		vol = f.get_volume()
		var defs := city.world.material_set.materials
		for id: int in f.get_materials():
			holds += defs[id].soak * defs[id].density * float(f.get_materials()[id]) if id < defs.size() else 0.0
	else:
		var first := true
		for o in part.get_shape_owners():
			for i in part.shape_owner_get_shape_count(o):
				var b: AABB = part.shape_owner_get_transform(o) * part.shape_owner_get_shape(o, i).get_debug_mesh().get_aabb()
				box = b if first else box.merge(b)
				first = false
		vol = box.get_volume()
	_local[part] = [box, vol, holds]
	return _local[part]
