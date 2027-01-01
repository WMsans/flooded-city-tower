class_name PressureTankToy
extends ToyProp
## Unstable pressurized fuel tank: gives 2 Fuel scoops and detonates immediately on hard impacts,
## sprinting player contact, Fire, or Charge while unfrosted. Shooting Frost stabilizes it for 15 s.

const GROUP := &"fuel_drum_toy"
const BLAST_RADIUS := 4.5
const BLAST_POWER := 4
const BLAST_HEAT := 800.0
const IMPACT_DETONATE_SPEED := 4.0
const SPRINT_CONTACT_DIST := 1.1
const SPRINT_CONTACT_SPEED := 5.5
const FROST_STABILIZE_TIME := 15.0
const PROX_EVERY := 0.5
const TANK_RADIUS := 0.38
const TANK_HEIGHT := 1.06

var frosted_timer := 0.0

var _prox_clock := 0.0
var _pulse_clock := 0.0
var _tank_meshes: Array[MeshInstance3D] = []
var _band_meshes: Array[MeshInstance3D] = []
var _tank_mat: StandardMaterial3D
var _band_mat: StandardMaterial3D
var _rig_built := false
var _tank_vfx := {}


func _init() -> void:
	toy_mass = 18.0
	carryable = true
	magnetic = true
	max_scoops = 2
	scoop_amount = 16
	buoyant = true
	float_height = 0.42
	carry_offset = Vector3(0.0, -0.25, -1.65)


func _ready() -> void:
	_build_rig()
	super._ready()


func _build_rig() -> void:
	if _rig_built:
		return
	_rig_built = true

	var col := CollisionShape3D.new()
	col.name = &"BodyShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = TANK_RADIUS
	cyl.height = TANK_HEIGHT
	col.shape = cyl
	col.position = Vector3(0.0, TANK_HEIGHT * 0.5, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = &"Visual"
	add_child(visual_root)

	_tank_mat = StandardMaterial3D.new()
	_tank_mat.albedo_color = Color(0.82, 0.16, 0.12)
	_tank_mat.roughness = 0.48

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.26, 0.29, 0.34)
	steel_mat.roughness = 0.62

	_band_mat = StandardMaterial3D.new()
	_band_mat.albedo_color = Color(0.95, 0.72, 0.12)
	_band_mat.roughness = 0.52

	# Main cylinder tank body
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.34
	cm.bottom_radius = 0.34
	cm.height = 0.78
	cm.radial_segments = 12
	body.mesh = cm
	body.material_override = _tank_mat
	body.position = Vector3(0.0, 0.52, 0.0)
	visual_root.add_child(body)
	_tank_meshes.append(body)

	# Rounded top & bottom caps
	for cap_y in [0.16, 0.88]:
		var cap := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.34
		sm.height = 0.30
		sm.radial_segments = 12
		sm.rings = 4
		cap.mesh = sm
		cap.material_override = _tank_mat
		cap.position = Vector3(0.0, cap_y, 0.0)
		visual_root.add_child(cap)
		_tank_meshes.append(cap)

	# Steel reinforcement collars
	for ring_y in [0.28, 0.76]:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.365
		rm.bottom_radius = 0.365
		rm.height = 0.06
		rm.radial_segments = 12
		ring.mesh = rm
		ring.material_override = steel_mat
		ring.position = Vector3(0.0, ring_y, 0.0)
		visual_root.add_child(ring)

	# Center hazard warning stripe
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.352
	bm.bottom_radius = 0.352
	bm.height = 0.14
	bm.radial_segments = 12
	band.mesh = bm
	band.material_override = _band_mat
	band.position = Vector3(0.0, 0.52, 0.0)
	visual_root.add_child(band)
	_band_meshes.append(band)

	# Top pressure valve stem + wheel
	var stem := MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = 0.05
	stm.bottom_radius = 0.07
	stm.height = 0.16
	stm.radial_segments = 8
	stem.mesh = stm
	stem.material_override = steel_mat
	stem.position = Vector3(0.0, 1.02, 0.0)
	visual_root.add_child(stem)

	var wheel := MeshInstance3D.new()
	var wm := TorusMesh.new()
	wm.inner_radius = 0.08
	wm.outer_radius = 0.12
	wm.rings = 10
	wm.ring_segments = 6
	wheel.mesh = wm
	wheel.material_override = _band_mat
	wheel.position = Vector3(0.0, 1.10, 0.0)
	visual_root.add_child(wheel)
	_band_meshes.append(wheel)

	vfx_root = Node3D.new()
	vfx_root.name = &"Vfx"
	add_child(vfx_root)

	siphon_area = Area3D.new()
	siphon_area.name = &"SiphonArea"
	siphon_area.collision_layer = SIPHON_LAYER
	siphon_area.collision_mask = 0
	var s_col := CollisionShape3D.new()
	var s_ball := SphereShape3D.new()
	s_ball.radius = 1.0
	s_col.shape = s_ball
	s_col.position = Vector3(0.0, 0.55, 0.0)
	siphon_area.add_child(s_col)
	add_child(siphon_area)


## Compatible with FuelDrumToy's ignite(fuse_seconds) signature for cross-hazard ignition.
func ignite(_fuse_seconds: float = 0.0) -> void:
	if proxy_mode or depleted or frosted_timer > 0.0:
		return
	_detonate()


func _apply_mode() -> void:
	super._apply_mode()
	# Rebind shared refs to the cel-safe duplicated materials created by ToyProp._apply_mode().
	if not _tank_meshes.is_empty() and _tank_meshes[0].material_override is StandardMaterial3D:
		_tank_mat = _tank_meshes[0].material_override as StandardMaterial3D
		for mi in _tank_meshes:
			mi.material_override = _tank_mat
	if not _band_meshes.is_empty() and _band_meshes[0].material_override is StandardMaterial3D:
		_band_mat = _band_meshes[0].material_override as StandardMaterial3D
		for mi in _band_meshes:
			mi.material_override = _band_mat
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	if is_vfx_live() and _tank_vfx.is_empty() and vfx_root != null:
		_tank_vfx = ElementalVfx.attach_pressure_tank_vfx(vfx_root)
	_update_visual_state()


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	if frost > 0.3:
		frosted_timer = FROST_STABILIZE_TIME
		_update_visual_state()
		return
	if frosted_timer > 0.0:
		return
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	var charge := ToyProp.chem_field(st, &"charge", 0.0)
	if temp >= 200.0 or fire >= 0.3 or charge >= 0.3:
		_detonate()


func _on_impact_collision(speed: float) -> void:
	if not encased and frosted_timer <= 0.0 and speed > IMPACT_DETONATE_SPEED:
		_detonate()


func _on_nearby_blast(_center: Vector3, _radius: float, _dist: float) -> void:
	if frosted_timer <= 0.0:
		_detonate()


func _tick_live(dt: float) -> void:
	_pulse_clock += dt
	if frosted_timer > 0.0:
		frosted_timer = maxf(0.0, frosted_timer - dt)
		_update_visual_state()
		return
	_update_visual_state()

	for p in _contact_players(SPRINT_CONTACT_DIST):
		if p.velocity.length() > SPRINT_CONTACT_SPEED:
			_detonate()
			return

	if not is_instance_valid(city) or not is_instance_valid(city.world):
		return
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	var chem := city.world.get_chemistry(global_position + Vector3.DOWN * 0.2)
	if float(chem.get("frost", 0.0)) > 0.3:
		return
	var temp := float(chem.get("temperature", 20.0))
	var charge := float(chem.get("charge", 0.0))
	if bool(chem.get("burning", false)) or temp >= 200.0 or charge >= 0.3:
		_detonate()


func _update_visual_state() -> void:
	if _tank_mat == null or _band_mat == null:
		return
	if frosted_timer > 0.0:
		_tank_mat.albedo_color = Color(0.56, 0.80, 0.94)
		_tank_mat.emission_enabled = true
		_tank_mat.emission = Color(0.45, 0.82, 1.0)
		_tank_mat.emission_energy_multiplier = 0.45
		_band_mat.emission_enabled = false
	else:
		_tank_mat.albedo_color = Color(0.82, 0.16, 0.12)
		_tank_mat.emission_enabled = false
		var pulse := 0.5 + 0.5 * sin(_pulse_clock * TAU * 2.2)
		_band_mat.emission_enabled = true
		_band_mat.emission = Color(1.0, 0.48, 0.08)
		_band_mat.emission_energy_multiplier = 0.4 + 0.9 * pulse
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if _tank_vfx.is_empty():
		return
	var live := is_vfx_live()
	var frosted := frosted_timer > 0.0
	ElementalVfx.set_emitters(_tank_vfx.unstable_emitters, live and not frosted)
	ElementalVfx.set_emitters(_tank_vfx.frost_emitters, live and frosted)
	# The frost visibly wears off over the last 3 s.
	ElementalVfx.set_emitters_rate(_tank_vfx.frost_emitters, 1.0,
		clampf(frosted_timer / 3.0, 0.25, 1.0) if frosted else 1.0)
	var light: OmniLight3D = _tank_vfx.valve_light
	light.visible = live and not frosted
	light.light_energy = 0.35 + 0.75 * (0.5 + 0.5 * sin(_pulse_clock * TAU * 2.2))


func _detonate() -> void:
	if depleted:
		return
	var pos := global_position
	var w := city.world if is_instance_valid(city) else null
	_deplete()
	if is_instance_valid(w):
		w.explode(pos, BLAST_RADIUS, BLAST_POWER, BLAST_HEAT)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.FUEL, "state": {"oil": 1.0}, "amount": scoop_amount}
