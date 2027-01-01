class_name SteamLeakHazard
extends WorldHazard
## Directional scalding steam jet aligned along surface_normal. Non-siphonable.
## Muffled when plugged by Layer-1 voxels; core scalds dry players, while wet players or the outer rim get safe lift.
## Shooting frost freezes the nozzle shut with an ice plug and clears the hazard.

const JET_LENGTH := 4.5
const CORE_RADIUS := 0.75
const OUTER_RADIUS := 1.35
const PLUG_CHECK_DIST := 0.85
const TICK_EVERY := 0.25 ## 4 Hz live update
const SCALD_DPS := 12.0
const LIFT_SPEED := 14.0
const ICE_PLUG_OFFSET := 0.3
const ICE_PLUG_RADIUS := 0.65

var plugged := false

var _tick_clock := 0.0
var _pipe_root: Node3D
var _jet: Node3D
var _hit_shape: CollisionShape3D


func _init() -> void:
	max_scoops = 0


func _apply_mode() -> void:
	super._apply_mode()
	_apply_surface_alignment()


func _build_visuals() -> void:
	var align := _surface_basis()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.58, 0.42, 0.24)
	brass_mat.roughness = 0.64

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.28, 0.28, 0.30)
	iron_mat.roughness = 0.72

	_pipe_root = Node3D.new()
	_pipe_root.name = &"PipeAligned"
	_pipe_root.transform = Transform3D(align, Vector3.ZERO)
	visual_root.add_child(_pipe_root)

	var flange := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.48
	fm.bottom_radius = 0.54
	fm.height = 0.20
	fm.radial_segments = 10
	flange.mesh = fm
	flange.material_override = iron_mat
	flange.position = Vector3(0.0, 0.10, 0.0)
	_pipe_root.add_child(flange)

	var pipe := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.32
	pm.bottom_radius = 0.38
	pm.height = 0.65
	pm.radial_segments = 10
	pipe.mesh = pm
	pipe.material_override = brass_mat
	pipe.position = Vector3(0.0, 0.48, 0.0)
	_pipe_root.add_child(pipe)

	# Steam jet plume under Vfx
	_jet = Node3D.new()
	_jet.name = &"SteamJet"
	_jet.transform = Transform3D(align, Vector3.ZERO)
	vfx_root.add_child(_jet)

	var core_mat := StandardMaterial3D.new()
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.albedo_color = Color(1.0, 0.96, 0.92, 0.42)
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var core_cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = OUTER_RADIUS * 0.72
	cm.bottom_radius = 0.36
	cm.height = JET_LENGTH
	cm.radial_segments = 10
	core_cone.mesh = cm
	core_cone.material_override = core_mat
	core_cone.position = Vector3(0.0, 0.72 + JET_LENGTH * 0.5, 0.0)
	_jet.add_child(core_cone)

	# HitBody shape on Layer 6
	_hit_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.5
	cyl.height = 0.9
	_hit_shape.shape = cyl
	hit_body.add_child(_hit_shape)
	_apply_surface_alignment()


func _tick_live(dt: float) -> void:
	_tick_clock -= dt
	if _tick_clock > 0.0:
		return
	var step := TICK_EVERY
	_tick_clock = TICK_EVERY

	if not is_instance_valid(city.world):
		return
	var axis := surface_normal
	var plug_hit := city.world.raycast(global_position + axis * 0.1, axis, PLUG_CHECK_DIST)
	plugged = not plug_hit.is_empty()
	if _jet != null:
		_jet.visible = not plugged
	if plugged:
		return

	for p in _players_within(JET_LENGTH + 1.0):
		var offset := (p.global_position + Vector3.UP * 0.9) - global_position
		var along := offset.dot(axis)
		if along < -0.1 or along > JET_LENGTH:
			continue
		var radial := (offset - axis * along).length()
		if radial > OUTER_RADIUS:
			continue
		var wet_safe := p.chem != null and p.chem.wet > 0.4
		if radial < CORE_RADIUS and not wet_safe:
			p.hurt(SCALD_DPS * step, Wounds.BURN)
		else:
			p.release_climb()
			var cur := p.velocity.dot(axis)
			if cur < LIFT_SPEED:
				p.velocity += axis * (LIFT_SPEED - cur)
			if axis.y > 0.3:
				p.peak_y = p.global_position.y


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	if frost >= 0.4 or temp <= 0.0:
		if is_instance_valid(city.world):
			city.world.build_sphere(global_position + surface_normal * ICE_PLUG_OFFSET, ICE_PLUG_RADIUS, Mat.ICE)
		mark_cleared()


func _apply_surface_alignment() -> void:
	var align := _surface_basis()
	var base_xf := Transform3D(align, Vector3.ZERO)
	if _pipe_root != null:
		_pipe_root.transform = base_xf
	if _jet != null:
		_jet.transform = base_xf
	if _hit_shape != null:
		_hit_shape.transform = Transform3D(align, align * Vector3(0.0, 0.45, 0.0))


func _surface_basis() -> Basis:
	var local_nrm := Basis.from_euler(rotation).inverse() * surface_normal
	var up := local_nrm.normalized() if local_nrm.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right := ref.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Basis(right, up, back)
