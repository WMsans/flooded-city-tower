class_name CryoVentHazard
extends WorldHazard
## Pressurized cryo vent aligned along surface_normal. Unlimited Frost siphon source.
## Can be capped/plugged with sprayed Layer-1 voxels; erupts a steam geyser when shot with fire.

const CONE_LENGTH := 4.0
const CONE_BASE_RADIUS := 0.45
const CONE_END_RADIUS := 1.65
const PLUG_CHECK_DIST := 0.85
const TICK_EVERY := 0.25 ## 4 Hz live update
const FROST_DPS := 10.0
const COLD_RATE := 0.16 ## per second in cone
const FREEZE_ADD := 0.35
const SCOOP_AMOUNT := 16

var plugged := false

var _tick_clock := 0.0
var _pipe_root: Node3D
var _plume: Node3D
var _hit_shape: CollisionShape3D
var _siphon_shape: CollisionShape3D


func _init() -> void:
	max_scoops = -1


func _apply_mode() -> void:
	super._apply_mode()
	_apply_surface_alignment()


func _build_visuals() -> void:
	var align := _surface_basis()

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.36, 0.46, 0.56)
	metal_mat.roughness = 0.68

	var frost_mat := StandardMaterial3D.new()
	frost_mat.albedo_color = Color(0.76, 0.92, 1.0)
	frost_mat.emission_enabled = true
	frost_mat.emission = Color(0.45, 0.78, 1.0)
	frost_mat.emission_energy_multiplier = 0.65
	frost_mat.roughness = 0.50

	_pipe_root = Node3D.new()
	_pipe_root.name = &"PipeAligned"
	_pipe_root.transform = Transform3D(align, Vector3.ZERO)
	visual_root.add_child(_pipe_root)

	var flange := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.52
	fm.bottom_radius = 0.58
	fm.height = 0.22
	fm.radial_segments = 10
	flange.mesh = fm
	flange.material_override = metal_mat
	flange.position = Vector3(0.0, 0.11, 0.0)
	_pipe_root.add_child(flange)

	var nozzle := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.38
	nm.bottom_radius = 0.44
	nm.height = 0.78
	nm.radial_segments = 10
	nozzle.mesh = nm
	nozzle.material_override = frost_mat
	nozzle.position = Vector3(0.0, 0.56, 0.0)
	_pipe_root.add_child(nozzle)

	# Translucent white mist cone VFX
	_plume = Node3D.new()
	_plume.name = &"FrostPlume"
	_plume.transform = Transform3D(align, Vector3.ZERO)
	vfx_root.add_child(_plume)

	var mist_mat := StandardMaterial3D.new()
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.albedo_color = Color(0.86, 0.96, 1.0, 0.32)
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = CONE_END_RADIUS
	cm.bottom_radius = CONE_BASE_RADIUS
	cm.height = CONE_LENGTH
	cm.radial_segments = 10
	cone.mesh = cm
	cone.material_override = mist_mat
	cone.position = Vector3(0.0, 0.8 + CONE_LENGTH * 0.5, 0.0)
	_plume.add_child(cone)

	# Colliders for HitBody (Layer 6) and SiphonArea (Layer 5)
	_hit_shape = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 1.0
	_hit_shape.shape = cyl
	hit_body.add_child(_hit_shape)

	if siphon_area != null:
		_siphon_shape = CollisionShape3D.new()
		var s_cyl := CylinderShape3D.new()
		s_cyl.radius = 0.72
		s_cyl.height = 1.2
		_siphon_shape.shape = s_cyl
		siphon_area.add_child(_siphon_shape)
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
	if _plume != null:
		_plume.visible = not plugged
	if plugged:
		return

	for p in _players_within(CONE_LENGTH + 1.0):
		var offset := (p.global_position + Vector3.UP * 0.9) - global_position
		var along := offset.dot(axis)
		if along < -0.2 or along > CONE_LENGTH:
			continue
		var radial := (offset - axis * along).length()
		var cone_r := lerpf(CONE_BASE_RADIUS, CONE_END_RADIUS, clampf(along / CONE_LENGTH, 0.0, 1.0))
		if radial <= cone_r:
			p.hurt(FROST_DPS * step, Wounds.FROST)
			if p.exposure != null:
				p.exposure.cold = minf(p.exposure.cold + COLD_RATE * step, 1.0)
				if p.exposure.has_method(&"hold_cold"):
					p.exposure.hold_cold(TICK_EVERY + 0.2)
				p.check_vitality()
			if p.chem != null:
				p.chem.add(&"frozen", FREEZE_ADD)

	# Stamp frost along the venting cone to glaze nearby walls/ledges slick
	for dist: float in [1.2, 2.5, 3.8]:
		city.world.add_element_sphere(global_position + axis * dist, 1.1,
			{"temperature": -30.0, "frost": 0.9}, 0.8, 12.0)


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	if temp >= 250.0 or fire >= 0.3:
		Geyser.erupt(city, global_position + surface_normal * 0.8, 1.0)


func _siphon_payload() -> Dictionary:
	return {
		"material": Mat.ICE,
		"state": {"temperature": -40.0, "frost": 1.0},
		"amount": SCOOP_AMOUNT,
	}


func _apply_surface_alignment() -> void:
	var align := _surface_basis()
	var base_xf := Transform3D(align, Vector3.ZERO)
	if _pipe_root != null:
		_pipe_root.transform = base_xf
	if _plume != null:
		_plume.transform = base_xf
	if _hit_shape != null:
		_hit_shape.transform = Transform3D(align, align * Vector3(0.0, 0.5, 0.0))
	if _siphon_shape != null:
		_siphon_shape.transform = Transform3D(align, align * Vector3(0.0, 0.6, 0.0))


func _surface_basis() -> Basis:
	var local_nrm := Basis.from_euler(rotation).inverse() * surface_normal
	var up := local_nrm.normalized() if local_nrm.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right := ref.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Basis(right, up, back)
