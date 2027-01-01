class_name BalanceBeamHazard
extends WorldHazard
## Static fulcrum pedestal supporting a real 6.5 x 0.50 x 1.8 m VoxelFragment plank pinned on a HingeJoint3D (+/-32 deg).
## Because the plank is a live Bodies VoxelFragment, sprayed voxels fuse natively onto it (shifting mass & CoM)
## and universal chemistry (fire, charge, Magnet) applies automatically.

const PLANK_SIZE := Vector3(6.5, 0.50, 1.8)
const PLANK_HALF := Vector3(3.25, 0.25, 0.9)
const PEDESTAL_SIZE := Vector3(0.55, 1.15, 1.9)
const PEDESTAL := preload("res://game/world/models/pedestal.glb")
const PIVOT_Y := 1.35
const TILT_LIMIT_DEG := 32.0
const PLANK_ANGULAR_DAMP := 2.8
const PLANK_LINEAR_DAMP := 0.5
const TEAR_POWER := 5
const BUILD_OFFSETS_Y := [12.0, 20.0, 32.0, 6.0, 0.0]
const AIR_PROBE_STEP := 0.75
const AIR_CLEARANCE := 0.25

@export var plank_material: int = Mat.TIMBER

var _pedestal: StaticBody3D
var _proxy_plank: MeshInstance3D
var _plank_body: RigidBody3D
var _plank_fragment: VoxelFragment
var _hinge: HingeJoint3D
var _plank_spawned := false


func _init() -> void:
	max_scoops = 0


func _exit_tree() -> void:
	_free_plank()


func mark_cleared() -> void:
	_free_plank()
	if _pedestal != null:
		_pedestal.collision_layer = 0
		_set_shapes_disabled(_pedestal, true)
	super.mark_cleared()


func _apply_mode() -> void:
	super._apply_mode()
	var live := not proxy_mode and not cleared_flag
	if _pedestal != null:
		_pedestal.collision_layer = 1 if live else 0
		_pedestal.collision_mask = 0
		_set_shapes_disabled(_pedestal, not live)
	if live:
		# Keep HitBody empty so sprayer shots hit the real VoxelFragment plank directly.
		if hit_body != null:
			hit_body.collision_layer = 0
		if not _plank_spawned:
			_try_spawn_plank()
		if _proxy_plank != null:
			_proxy_plank.visible = _plank_body == null
	else:
		_free_plank()
		_plank_spawned = false
		if _proxy_plank != null:
			_proxy_plank.visible = not cleared_flag


func _build_visuals() -> void:
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.42, 0.44, 0.46)
	stone_mat.roughness = 0.78

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.24, 0.27, 0.31)
	steel_mat.roughness = 0.58

	var proxy_mat := StandardMaterial3D.new()
	proxy_mat.albedo_color = Mat.color(plank_material)
	proxy_mat.roughness = 0.76

	# Central fulcrum pedestal mesh + static Layer-1 collider
	var pedestal := PropModel.make(PEDESTAL, PEDESTAL_SIZE)
	PropModel.paint(pedestal, stone_mat.albedo_color)
	visual_root.add_child(pedestal)

	# Steel axle bearing cap across Z
	var axle := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 0.14
	am.bottom_radius = 0.14
	am.height = PEDESTAL_SIZE.z + 0.16
	am.radial_segments = 10
	axle.mesh = am
	axle.material_override = steel_mat
	axle.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	axle.position = Vector3(0.0, PIVOT_Y, 0.0)
	visual_root.add_child(axle)

	# Lightweight proxy plank shown while distant or waiting for voxel chunks
	_proxy_plank = MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = PLANK_SIZE
	_proxy_plank.mesh = prm
	_proxy_plank.material_override = proxy_mat
	_proxy_plank.position = Vector3(0.0, PIVOT_Y, 0.0)
	visual_root.add_child(_proxy_plank)

	_pedestal = StaticBody3D.new()
	_pedestal.name = &"FulcrumPedestal"
	_pedestal.collision_layer = 1
	_pedestal.collision_mask = 0
	var p_col := CollisionShape3D.new()
	var p_box := BoxShape3D.new()
	p_box.size = PEDESTAL_SIZE
	p_col.shape = p_box
	p_col.position = Vector3(0.0, PEDESTAL_SIZE.y * 0.5, 0.0)
	_pedestal.add_child(p_col)
	add_child(_pedestal)


func _tick_live(_dt: float) -> void:
	if not _plank_spawned:
		_try_spawn_plank()
		if _proxy_plank != null:
			_proxy_plank.visible = _plank_body == null
		return
	if _plank_body != null and not is_instance_valid(_plank_body):
		# Plank burned out or shattered; clean up the dangling joint without respawning.
		if _hinge != null and is_instance_valid(_hinge):
			_hinge.queue_free()
		_hinge = null
		_plank_body = null
		_plank_fragment = null


func _try_spawn_plank() -> void:
	if _plank_spawned or _pedestal == null or not is_instance_valid(city):
		return
	if not is_instance_valid(city.world) or not is_instance_valid(city.bodies):
		return

	var pivot_basis := global_basis.orthonormalized()
	var world_basis := city.world.global_basis.orthonormalized()
	var pivot_pos := global_position + pivot_basis.y * PIVOT_Y
	var build_pos: Variant = _find_clear_build_pos(pivot_pos, world_basis)
	if build_pos == null:
		return

	# Build and tear axis-aligned in voxel world space, then orient the fragment onto the pedestal
	# so the plank is never double-rotated by pivot_basis.
	var temp_xf := Transform3D(world_basis, build_pos as Vector3)
	city.world.build_box(temp_xf, PLANK_HALF, plank_material, true)
	var body := city.bodies.tear_box(temp_xf, PLANK_HALF, TEAR_POWER)
	if body == null:
		city.world.dig_box(temp_xf, PLANK_HALF, TEAR_POWER, true)
		return

	_plank_spawned = true
	_plank_body = body
	_plank_fragment = city.bodies.fragment_of(body)
	_plank_body.global_transform = Transform3D(pivot_basis, pivot_pos)
	_plank_body.reset_physics_interpolation()
	_plank_body.linear_velocity = Vector3.ZERO
	_plank_body.angular_velocity = Vector3.ZERO
	_plank_body.linear_damp = PLANK_LINEAR_DAMP
	_plank_body.angular_damp = PLANK_ANGULAR_DAMP
	_plank_body.sleeping = true

	_hinge = HingeJoint3D.new()
	_hinge.name = &"FulcrumHinge"
	_hinge.position = Vector3(0.0, PIVOT_Y, 0.0)
	_hinge.exclude_nodes_from_collision = true
	add_child(_hinge)
	_hinge.node_a = _pedestal.get_path()
	_hinge.node_b = _plank_body.get_path()
	_hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	_hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(TILT_LIMIT_DEG))
	_hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-TILT_LIMIT_DEG))
	_hinge.set_param(HingeJoint3D.PARAM_LIMIT_SOFTNESS, 0.9)
	_hinge.set_param(HingeJoint3D.PARAM_LIMIT_BIAS, 0.3)
	_hinge.set_param(HingeJoint3D.PARAM_LIMIT_RELAXATION, 1.0)

	if _proxy_plank != null:
		_proxy_plank.visible = false


func _find_clear_build_pos(pivot_pos: Vector3, basis: Basis) -> Variant:
	var pad := Vector3(PLANK_HALF.x + 0.5, PLANK_HALF.y + 0.5, PLANK_HALF.z + 0.5)
	for dy in BUILD_OFFSETS_Y:
		var candidate := pivot_pos + Vector3.UP * float(dy)
		var box := AABB(candidate - pad, pad * 2.0)
		if not city.world.is_area_ready(box, true):
			continue
		if is_instance_valid(city.world_hazards) and not city.world_hazards.is_box_clear_of_collapsibles(box):
			continue
		if _box_is_air(candidate, basis):
			return candidate
	return null


func _box_is_air(center: Vector3, basis: Basis) -> bool:
	var hx := PLANK_HALF.x + AIR_CLEARANCE
	var hy := PLANK_HALF.y + AIR_CLEARANCE
	var hz := PLANK_HALF.z + AIR_CLEARANCE
	var steps_x := maxi(1, ceili((hx * 2.0) / AIR_PROBE_STEP))
	var steps_z := maxi(1, ceili((hz * 2.0) / AIR_PROBE_STEP))
	for ix in steps_x + 1:
		var ox := lerpf(-hx, hx, float(ix) / float(steps_x))
		for oy in [-hy, 0.0, hy]:
			for iz in steps_z + 1:
				var oz := lerpf(-hz, hz, float(iz) / float(steps_z))
				var pt := center + basis * Vector3(ox, float(oy), oz)
				if city.world.get_density(pt) >= 0.5:
					return false
	return true


func _free_plank() -> void:
	if _hinge != null and is_instance_valid(_hinge):
		_hinge.node_a = NodePath()
		_hinge.node_b = NodePath()
		_hinge.queue_free()
	_hinge = null
	if _plank_body != null and is_instance_valid(_plank_body):
		if _plank_fragment != null and is_instance_valid(city) and is_instance_valid(city.world) \
				and is_instance_valid(city.bodies) and city.bodies.fragment_of(_plank_body) == _plank_fragment:
			city.bodies.retire(_plank_body)
		else:
			_plank_body.queue_free()
	_plank_body = null
	_plank_fragment = null
