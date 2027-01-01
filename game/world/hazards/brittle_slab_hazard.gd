class_name BrittleSlabHazard
extends WorldHazard
## Static 2.5 x 0.25 x 2.5 m cracked concrete slab over pits or gaps.
## Cracks and breaks 0.6 s after a Player or >=30 kg RigidBody3D steps onto it, unless reinforced with
## sprayed solid voxels underneath or on top. Breaks immediately on explosions or high-impulse hits.

const SLAB_SIZE := Vector3(2.5, 0.25, 2.5)
const WEIGHT_THRESHOLD := 30.0
const CRACK_DURATION := 0.6
const HIGH_IMPULSE_SPEED := 30.0
const BLAST_PAD := 1.5
const TRIGGER_MASK := 1 | 2 | 4 ## terrain/fragment bodies, player, toys
const REINFORCE_OFFSETS := [-0.8, 0.0, 0.8]
const DEBRIS_COUNT := 6

var _solid_body: StaticBody3D
var _weight_area: Area3D
var _cracking := false
var _crack_left := 0.0
var _jitter_rng := RandomNumberGenerator.new()


func _init() -> void:
	max_scoops = 0
	_jitter_rng.seed = 90311


func _exit_tree() -> void:
	if is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)


func mark_cleared() -> void:
	if _solid_body != null:
		_solid_body.collision_layer = 0
		_set_shapes_disabled(_solid_body, true)
	if _weight_area != null:
		_weight_area.collision_mask = 0
		_weight_area.monitoring = false
		_set_shapes_disabled(_weight_area, true)
	super.mark_cleared()


func _apply_mode() -> void:
	super._apply_mode()
	var live := not proxy_mode and not cleared_flag
	if _solid_body != null:
		_solid_body.collision_layer = 1 if live else 0
		_solid_body.collision_mask = 0
		_set_shapes_disabled(_solid_body, not live)
	if _weight_area != null:
		_weight_area.collision_layer = 0
		_weight_area.collision_mask = TRIGGER_MASK if live else 0
		_weight_area.monitoring = live
		_weight_area.monitorable = false
		_set_shapes_disabled(_weight_area, not live)
		if live and not _weight_area.body_entered.is_connected(_on_body_entered):
			_weight_area.body_entered.connect(_on_body_entered)
	if live and is_instance_valid(city) and is_instance_valid(city.world):
		if not city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.connect(_on_exploded)
	elif is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)


func _build_visuals() -> void:
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.56, 0.54, 0.50)
	concrete_mat.roughness = 0.78

	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(0.14, 0.13, 0.12)
	crack_mat.roughness = 0.80

	var rebar_mat := StandardMaterial3D.new()
	rebar_mat.albedo_color = Color(0.52, 0.28, 0.18)
	rebar_mat.roughness = 0.70

	var slab := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = SLAB_SIZE
	slab.mesh = sb
	slab.material_override = concrete_mat
	slab.position = Vector3(0.0, SLAB_SIZE.y * 0.5, 0.0)
	visual_root.add_child(slab)

	# Dark fracture seams on top surface
	var seams: Array = [
		[Vector3(-0.2, SLAB_SIZE.y + 0.008, 0.0), Vector3(2.1, 0.016, 0.07), 0.35],
		[Vector3(0.25, SLAB_SIZE.y + 0.008, -0.3), Vector3(1.5, 0.016, 0.055), -0.62],
		[Vector3(-0.55, SLAB_SIZE.y + 0.008, 0.45), Vector3(1.2, 0.016, 0.05), 1.05],
		[Vector3(0.65, SLAB_SIZE.y + 0.008, 0.5), Vector3(1.0, 0.016, 0.045), -0.2],
	]
	for s: Array in seams:
		var seam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = s[1]
		seam.mesh = bm
		seam.material_override = crack_mat
		seam.position = s[0]
		seam.rotation = Vector3(0.0, float(s[2]), 0.0)
		visual_root.add_child(seam)

	# Exposed rusted rebar rods poking from opposite sides
	for z in [-0.7, 0.0, 0.7]:
		var rod := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.025
		rm.bottom_radius = 0.025
		rm.height = SLAB_SIZE.x + 0.24
		rm.radial_segments = 6
		rod.mesh = rm
		rod.material_override = rebar_mat
		rod.rotation = Vector3(0.0, 0.0, PI * 0.5)
		rod.position = Vector3(0.0, SLAB_SIZE.y * 0.48, z)
		visual_root.add_child(rod)

	# Solid Layer 1 walkable floor collider (outside Visual so cel pass never strips it)
	_solid_body = StaticBody3D.new()
	_solid_body.name = &"SlabSolid"
	_solid_body.collision_layer = 1
	_solid_body.collision_mask = 0
	var solid_col := CollisionShape3D.new()
	var solid_box := BoxShape3D.new()
	solid_box.size = SLAB_SIZE
	solid_col.shape = solid_box
	solid_col.position = Vector3(0.0, SLAB_SIZE.y * 0.5, 0.0)
	_solid_body.add_child(solid_col)
	add_child(_solid_body)

	# Layer 6 HitBody for sprayer shots
	var hit_col := CollisionShape3D.new()
	var hit_box := BoxShape3D.new()
	hit_box.size = SLAB_SIZE + Vector3(0.0, 0.08, 0.0)
	hit_col.shape = hit_box
	hit_col.position = Vector3(0.0, SLAB_SIZE.y * 0.5, 0.0)
	hit_body.add_child(hit_col)

	# Top weight detection Area3D
	_weight_area = Area3D.new()
	_weight_area.name = &"WeightArea"
	_weight_area.collision_layer = 0
	_weight_area.collision_mask = TRIGGER_MASK
	var trig_col := CollisionShape3D.new()
	var trig_box := BoxShape3D.new()
	trig_box.size = Vector3(SLAB_SIZE.x - 0.1, 0.36, SLAB_SIZE.z - 0.1)
	trig_col.shape = trig_box
	trig_col.position = Vector3(0.0, SLAB_SIZE.y + 0.14, 0.0)
	_weight_area.add_child(trig_col)
	add_child(_weight_area)


func _tick_live(dt: float) -> void:
	if _cracking:
		_crack_left -= dt
		if visual_root != null:
			visual_root.position = Vector3(
				_jitter_rng.randf_range(-0.045, 0.045),
				_jitter_rng.randf_range(-0.02, 0.02),
				_jitter_rng.randf_range(-0.045, 0.045)
			)
		if _crack_left <= 0.0:
			if _is_reinforced():
				_cancel_break()
			else:
				_break_now()
		return

	if _weight_area != null and _weight_area.monitoring:
		for body in _weight_area.get_overlapping_bodies():
			if _triggers_weight(body):
				_start_crack()
				return


func _on_body_entered(body: Node) -> void:
	if proxy_mode or cleared_flag or _cracking:
		return
	if _triggers_weight(body):
		_start_crack()


func _triggers_weight(body: Node) -> bool:
	if body == null or body == _solid_body:
		return false
	if body is Player:
		return true
	if body is RigidBody3D and (body as RigidBody3D).mass >= WEIGHT_THRESHOLD:
		return true
	return false


func _start_crack() -> void:
	if _cracking or cleared_flag:
		return
	if _is_reinforced():
		return
	_cracking = true
	_crack_left = CRACK_DURATION


func _cancel_break() -> void:
	_cracking = false
	_crack_left = 0.0
	if visual_root != null:
		visual_root.position = Vector3.ZERO


func _is_reinforced() -> bool:
	if not is_instance_valid(city) or not is_instance_valid(city.world):
		return false
	var under_hits := 0
	var top_hits := 0
	var bx := global_basis
	for ox in REINFORCE_OFFSETS:
		for oz in REINFORCE_OFFSETS:
			var under_pt := global_position + bx * Vector3(float(ox), -0.32, float(oz))
			if city.world.get_density(under_pt) >= 0.5:
				under_hits += 1
			var top_pt := global_position + bx * Vector3(float(ox), SLAB_SIZE.y + 0.22, float(oz))
			if city.world.get_density(top_pt) >= 0.5:
				top_hits += 1
	return under_hits >= 2 or top_hits >= 2


func _on_shot(_mat: int, _st: Dictionary, _hit_pos: Vector3, vel: Vector3, _splash: bool) -> void:
	if vel.length() >= HIGH_IMPULSE_SPEED and not _is_reinforced():
		_break_now()


func _on_exploded(center: Vector3, radius: float, _res: Dictionary) -> void:
	if proxy_mode or cleared_flag:
		return
	if global_position.distance_to(center) <= radius + BLAST_PAD:
		_break_now()


func _break_now() -> void:
	if cleared_flag:
		return
	if _solid_body != null:
		_solid_body.collision_layer = 0
		_set_shapes_disabled(_solid_body, true)
	if _weight_area != null:
		_weight_area.collision_mask = 0
		_weight_area.monitoring = false
		_set_shapes_disabled(_weight_area, true)
	if is_instance_valid(city) and is_instance_valid(city.debris):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(site_id.hash()) if site_id != &"" else 71293
		for i in DEBRIS_COUNT:
			var offset := Vector3(rng.randf_range(-0.9, 0.9), SLAB_SIZE.y * 0.5, rng.randf_range(-0.9, 0.9))
			var vel := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.8, 0.6), rng.randf_range(-1.2, 1.2))
			city.debris.spawn_piece(global_position + global_basis * offset, Mat.BROKEN_CONCRETE, vel)
	mark_cleared()
