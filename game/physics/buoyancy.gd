class_name Buoyancy
extends Node
## The flood holds things up: each part in the water is lifted by the water it displaces, pushed back upright as a
## floating hull is, and slowed by it. A part's volume is its voxels' for a torn piece, its collision box's for anything else.

const DENSITY := 1000.0 ## kg/m3
const DRAG := 900.0 ## N per (m/s) per m3 under water, along the water: a floating hull's drag is its mass times 0.9/s, so Stream water recoil settles at ~7 m/s within about 1 s
const HEAVE_DRAG := 4000.0 ## the same, up and down: about half of critical for a slab, so bobbing dies within a swell or two
const SPIN_DRAG := 300.0 ## the same, turning

@export var city: CityWorld

var last_usec := 0 ## what the last physics frame cost, for the benchmark and the test

var _local := {} ## part -> [local AABB, volume]: refreshed when a piece changes
var _level := NAN ## the flood's level last frame: a change wakes everything
var _frame := 0
var _slices: Array = [] ## this round's RigidBody3Ds per slice

const SLICES := 2 ## a body is updated every second physics frame (30 Hz); its force holds in between, fast enough to hold a light hull level


func _ready() -> void:
	city.ready.connect(func() -> void: # the city's own parts are ready after this node
		city.bodies.body_made.connect(func(b: RigidBody3D, _f: VoxelFragment) -> void: _local.erase(b))
		city.bodies.body_gone.connect(func(b: RigidBody3D) -> void: _local.erase(b))
		city.world.fragment_changed.connect(func(f: VoxelFragment, _r: Dictionary) -> void: _local.erase(city.bodies.body_of(f))),
		CONNECT_ONE_SHOT)


func _physics_process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var level := city.flood.level
	var risen := level != _level # settled floaters sleep; a moving flood wakes them
	_level = level
	_frame = (_frame + 1) % SLICES
	var lift := DENSITY * float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) # N per m3 under water
	if _frame == 0 or risen: # who is in which slice, once a round
		_slices = []
		for i in SLICES:
			_slices.append([])
		for container: Node in [city.parts, city.debris]:
			if container == null:
				continue
			for n in container.get_children():
				var body := n as RigidBody3D
				if body and not body.is_queued_for_deletion():
					_slices[0 if risen else body.get_instance_id() % SLICES].append(body)
	var hold := SLICES * get_physics_process_delta_time() # seconds a force is held
	for entry: Variant in _slices[0 if risen else _frame]:
		if not is_instance_valid(entry):
			continue # freed since the round began
		var body := entry as RigidBody3D
		if body == null or body.is_queued_for_deletion():
			continue
		if body.freeze or (body.sleeping and not risen):
			body.constant_force = Vector3.ZERO # nothing: clears what it had
			body.constant_torque = Vector3.ZERO
			continue
		var xf := body.global_transform
		var shape: Array = _shape_of(body)
		var box: AABB = shape[0]
		var centre := xf * box.get_center()
		var up := xf.basis.y.normalized()
		var reach := absf(up.y) * box.size.y * 0.5 + (1.0 - absf(up.y)) * maxf(box.size.x, box.size.z) * 0.5 # how far it reaches down, tilted
		var under := clampf((level - (centre.y - reach)) / (reach * 2.0), 0.0, 1.0)
		if under <= 0.0:
			body.constant_force = Vector3.ZERO
			body.constant_torque = Vector3.ZERO
			continue
		var wet: float = shape[1] * under
		var soaked := 0.0 # what soaked-up water weighs: a sponge of foam goes under
		if shape[2] > 0.0:
			var f := city.bodies.fragment_of(body)
			soaked = shape[2] * f.get_wetness() if f else 0.0
		var s := PhysicsServer3D.body_get_direct_state(body.get_rid())
		var com := body.global_position + (body.global_basis * body.center_of_mass if body.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM else (s.center_of_mass if s else Vector3.ZERO))
		var r := centre + Vector3.DOWN * reach * (1.0 - under) - com # the middle of what is under water
		var ang := body.angular_velocity
		var v := body.linear_velocity + ang.cross(r)
		# Drag is held for a whole slice, so it may at most stop the body in that time: more would throw it back.
		var stop := body.mass / hold
		var drag := Vector3(v.x * DRAG, v.y * HEAVE_DRAG, v.z * DRAG) * wet
		drag = Vector3(signf(drag.x) * minf(absf(drag.x), absf(v.x) * stop), signf(drag.y) * minf(absf(drag.y), absf(v.y) * stop),
			signf(drag.z) * minf(absf(drag.z), absf(v.z) * stop))
		var force := Vector3(0.0, lift * wet - soaked * lift / DENSITY, 0.0) - drag
		# A floating hull is pushed back upright: the water under a tilted hull moves to its lower side. Its righting
		# moment is the lift times how far that moves (the metacentric height), here a third of the hull's narrow width.
		var right := lift * wet * minf(box.size.x, box.size.z) / 3.0
		var torque := r.cross(force) + up.cross(Vector3.UP) * right - ang * SPIN_DRAG * wet
		if risen and force != Vector3.ZERO:
			body.sleeping = false
		body.constant_force = force # held until this body's next slice
		body.constant_torque = torque # taken about the centre of mass, as the engine applies it
	last_usec = Time.get_ticks_usec() - t0


## [local AABB, volume m3, kg of water it holds soaked through] of a body.
func _shape_of(part: RigidBody3D) -> Array:
	if _local.has(part):
		return _local[part]
	var f := city.bodies.fragment_of(part)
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
		if part.get_meta(&"terrain_piece", false):
			var mat_id := int(part.get_meta(&"material_id", -1))
			var defs := city.world.material_set.materials if city.world and city.world.material_set else []
			if mat_id >= 0 and mat_id < defs.size() and defs[mat_id] != null and defs[mat_id].density > 0.0:
				vol = part.mass / defs[mat_id].density
	_local[part] = [box, vol, holds]
	var forget_cb := _forget.bind(part)
	if not part.tree_exiting.is_connected(forget_cb):
		part.tree_exiting.connect(forget_cb, CONNECT_ONE_SHOT)
	return _local[part]


func _forget(part: RigidBody3D) -> void:
	_local.erase(part)
