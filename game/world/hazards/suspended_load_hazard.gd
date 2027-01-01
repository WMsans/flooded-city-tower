class_name SuspendedLoadHazard
extends WorldHazard
## Overhead H2 Timber strut suspending an 80 kg magnetic steel or fuel crate.
## Fire, Oil, Charge, Blast, or siphoning the strut severs it and drops the crate.
## On landing (>4 m/s), calls VoxelWorld.impact(pos, 80 * speed) and explodes if fuel variant.

const STRUT_Y := 4.0
const CEILING_CRATE_Y := -1.85
const STRUT_SIZE := Vector3(2.2, 0.42, 0.55)
const LOG := preload("res://game/world/models/log.glb")
const WOOD_CRATE := preload("res://game/world/models/wood_crate.glb")
const STEEL_CRATE := preload("res://game/world/models/metal_block.glb")
const CRATE_Y := 2.4
const CRATE_SIZE := Vector3(1.5, 1.35, 1.5)
const CRATE_MASS := 80.0
const DROP_IMPACT_SPEED := 4.0
const FUEL_BLAST_RADIUS := 4.0
const FUEL_BLAST_POWER := 4
const FUEL_BLAST_HEAT := 800.0
const BLAST_PAD := 1.5
const SEVER_SHOT_SPEED := 30.0
const SCOOP_AMOUNT := 16

@export var is_fuel_variant := false

var _crate_vfx := {}
var _severed := false
var _landed := false
var _crate: LoadCrate
var _strut_visual: Node3D
var _cable_visual: MeshInstance3D
var _cable_mesh: CylinderMesh
var _hit_col: CollisionShape3D
var _siphon_col: CollisionShape3D


static func strut_offset_for_normal(n: Vector3) -> float:
	return -STRUT_SIZE.y * 0.5 if n.y < -0.5 else STRUT_Y


static func crate_offset_for_normal(n: Vector3) -> float:
	return CEILING_CRATE_Y if n.y < -0.5 else CRATE_Y


class LoadCrate extends ToyProp:
	var owner_hazard: SuspendedLoadHazard

	func _init() -> void:
		toy_mass = CRATE_MASS
		carryable = false
		magnetic = true
		max_scoops = 0
		buoyant = false

	func _update_terrain_ready() -> void:
		if owner_hazard != null and not owner_hazard._severed:
			_terrain_ready = false
			freeze = true
			return
		super._update_terrain_ready()

	func _on_impact_collision(speed: float) -> void:
		if owner_hazard != null:
			owner_hazard._on_crate_impact(speed)


func _init() -> void:
	max_scoops = 1


func set_fuel_variant(val: bool) -> void:
	is_fuel_variant = val


func _exit_tree() -> void:
	if is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)


func _apply_mode() -> void:
	super._apply_mode()
	_apply_layout()
	var live := not proxy_mode and not cleared_flag
	if _crate != null and is_instance_valid(_crate):
		_crate.setup(city, Vector3.FORWARD, not live)
		if live and not _severed:
			_crate.freeze = true
			_crate.add_to_group(&"magnetic_toy")
		# Built here rather than in the crate so a proxy hazard never builds it.
		if live and is_fuel_variant and _crate.vfx_root != null:
			if _crate_vfx.is_empty():
				_crate_vfx = ElementalVfx.attach_fuel_crate_vfx(_crate.vfx_root)
			ElementalVfx.set_emitters(_crate_vfx.emitters, true)
	if _strut_visual != null:
		_strut_visual.visible = not _severed
	if _cable_visual != null:
		_cable_visual.visible = not _severed
	if _severed:
		if hit_body != null:
			hit_body.collision_layer = 0
			_set_shapes_disabled(hit_body, true)
		if siphon_area != null:
			siphon_area.collision_layer = 0
			siphon_area.monitoring = false
			siphon_area.monitorable = false
			_set_shapes_disabled(siphon_area, true)
	if live and not _severed and is_instance_valid(city) and is_instance_valid(city.world):
		if not city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.connect(_on_exploded)
	elif is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)


func _build_visuals() -> void:
	var timber_mat := StandardMaterial3D.new()
	timber_mat.albedo_color = Color(0.56, 0.36, 0.18)
	timber_mat.roughness = 0.78

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.24, 0.27, 0.32)
	steel_mat.roughness = 0.62

	_strut_visual = Node3D.new()
	_strut_visual.name = &"TimberStrut"
	_strut_visual.position = Vector3(0.0, STRUT_Y, 0.0)
	visual_root.add_child(_strut_visual)

	var beam := PropModel.make(LOG, STRUT_SIZE, Basis(Vector3.UP, -PI * 0.25))
	beam.position.y = -STRUT_SIZE.y * 0.5
	_strut_visual.add_child(beam)

	# Steel mounting brackets at strut ends
	for sx in [-1.0, 1.0]:
		var bracket := MeshInstance3D.new()
		var brm := BoxMesh.new()
		brm.size = Vector3(0.22, 0.56, 0.64)
		bracket.mesh = brm
		bracket.material_override = steel_mat
		bracket.position = Vector3(sx * (STRUT_SIZE.x * 0.5 - 0.06), 0.0, 0.0)
		_strut_visual.add_child(bracket)

	# Suspension cable from strut to crate
	_cable_visual = MeshInstance3D.new()
	_cable_mesh = CylinderMesh.new()
	_cable_mesh.top_radius = 0.04
	_cable_mesh.bottom_radius = 0.04
	_cable_mesh.radial_segments = 6
	_cable_visual.mesh = _cable_mesh
	_cable_visual.material_override = steel_mat
	visual_root.add_child(_cable_visual)

	# HitBody (Layer 6) and SiphonArea (Layer 5) wrap the timber strut
	_hit_col = CollisionShape3D.new()
	var hit_box := BoxShape3D.new()
	hit_box.size = STRUT_SIZE + Vector3(0.15, 0.25, 0.25)
	_hit_col.shape = hit_box
	hit_body.add_child(_hit_col)

	if siphon_area != null:
		_siphon_col = CollisionShape3D.new()
		var s_box := BoxShape3D.new()
		s_box.size = STRUT_SIZE + Vector3(0.3, 0.4, 0.4)
		_siphon_col.shape = s_box
		siphon_area.add_child(_siphon_col)

	# 80 kg magnetic crate (kept outside visual_root so cel pass preserves its CollisionShape3D)
	_crate = LoadCrate.new()
	_crate.name = &"SuspendedCrate"
	_crate.owner_hazard = self

	var c_col := CollisionShape3D.new()
	var c_box := BoxShape3D.new()
	c_box.size = CRATE_SIZE
	c_col.shape = c_box
	_crate.add_child(c_col)

	var c_vis := Node3D.new()
	c_vis.name = &"Visual"
	_crate.add_child(c_vis)

	var crate := PropModel.make(WOOD_CRATE if is_fuel_variant else STEEL_CRATE, CRATE_SIZE)
	PropModel.paint(crate, Color(1.0, 0.34, 0.26) if is_fuel_variant else Color(0.46, 0.52, 0.62), true)
	crate.position.y = -CRATE_SIZE.y * 0.5
	c_vis.add_child(crate)

	if is_fuel_variant:
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.92, 0.70, 0.14)
		trim_mat.roughness = 0.52
		var band := MeshInstance3D.new()
		var band_mesh := BoxMesh.new()
		band_mesh.size = Vector3(CRATE_SIZE.x + 0.04, 0.18, CRATE_SIZE.z + 0.04)
		band.mesh = band_mesh
		band.material_override = trim_mat
		c_vis.add_child(band)

	var c_vfx := Node3D.new()
	c_vfx.name = &"Vfx"
	_crate.add_child(c_vfx)

	add_child(_crate)
	_apply_layout()


func _apply_layout() -> void:
	var sy := strut_offset_for_normal(surface_normal)
	var cy := crate_offset_for_normal(surface_normal)
	var crate_top := cy + CRATE_SIZE.y * 0.5
	var strut_bot := sy - STRUT_SIZE.y * 0.5
	var cable_h := maxf(strut_bot - crate_top, 0.1)
	if _strut_visual != null:
		_strut_visual.position = Vector3(0.0, sy, 0.0)
	if _cable_mesh != null:
		_cable_mesh.height = cable_h
	if _cable_visual != null:
		_cable_visual.position = Vector3(0.0, (strut_bot + crate_top) * 0.5, 0.0)
	if _hit_col != null:
		_hit_col.position = Vector3(0.0, sy, 0.0)
	if _siphon_col != null:
		_siphon_col.position = Vector3(0.0, sy, 0.0)
	if _crate != null and is_instance_valid(_crate) and not _severed:
		_crate.position = Vector3(0.0, cy, 0.0)


func siphon_scoop() -> Dictionary:
	if not can_siphon() or _severed:
		return {}
	scoops_left = 0
	sever()
	return {"material": Mat.TIMBER, "state": {}, "amount": SCOOP_AMOUNT}


func sever() -> void:
	if _severed or proxy_mode:
		return
	_severed = true
	if _strut_visual != null:
		_strut_visual.visible = false
	if _cable_visual != null:
		_cable_visual.visible = false
	if hit_body != null:
		hit_body.collision_layer = 0
		_set_shapes_disabled(hit_body, true)
	if siphon_area != null:
		siphon_area.collision_layer = 0
		siphon_area.monitoring = false
		siphon_area.monitorable = false
		_set_shapes_disabled(siphon_area, true)
	if is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)
	if _crate != null and is_instance_valid(_crate) and not _crate.depleted:
		_crate.freeze = false
		_crate.sleeping = false
		_crate.collision_layer = ToyProp.BODY_LAYER
		_crate.collision_mask = ToyProp.BODY_MASK
		_crate.linear_velocity = Vector3.DOWN * 0.5


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, vel: Vector3, _splash: bool) -> void:
	if _severed:
		return
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	var oil := ToyProp.shot_oil(mat, st)
	var charge := ToyProp.chem_field(st, &"charge", 0.0)
	if temp >= 200.0 or fire >= 0.3 or oil >= ToyProp.OIL_IGNITION or charge >= 0.3 or vel.length() >= SEVER_SHOT_SPEED:
		sever()


func _on_exploded(center: Vector3, radius: float, _res: Dictionary) -> void:
	if proxy_mode or cleared_flag or _severed:
		return
	var strut_pos := global_position + global_basis.y * strut_offset_for_normal(surface_normal)
	if strut_pos.distance_to(center) <= radius + BLAST_PAD:
		sever()


func _on_crate_impact(speed: float) -> void:
	if not _severed or _landed or speed <= DROP_IMPACT_SPEED:
		return
	_landed = true
	var pos := _crate.global_position if (_crate != null and is_instance_valid(_crate)) else global_position
	var state := PhysicsServer3D.body_get_direct_state(_crate.get_rid()) if (_crate != null and is_instance_valid(_crate)) else null
	if state != null and state.get_contact_count() > 0:
		pos = state.get_contact_collider_position(0)
	if is_instance_valid(city) and is_instance_valid(city.world):
		city.world.impact(pos, CRATE_MASS * speed)
	if is_fuel_variant:
		var w := city.world if is_instance_valid(city) else null
		if is_instance_valid(w):
			w.explode(pos, FUEL_BLAST_RADIUS, FUEL_BLAST_POWER, FUEL_BLAST_HEAT)
		mark_cleared()
	else:
		# Keep the steel crate physically resting in the world until tile eviction.
		cleared_flag = true
		set_physics_process(false)
		cleared.emit(site_id)
