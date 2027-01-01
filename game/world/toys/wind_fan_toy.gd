class_name WindFanToy
extends ToyProp
## Industrial directional wind fan: blows physics bodies and voxel chemistry along its -Z axis.
## Shooting chemistry into the fan loads WindCone.carry for 2.5 s so Fire/Frost/Oil/Water/Charge project downwind.

const FAN_STRENGTH := 4200.0
const FAN_LENGTH := 12.0
const FAN_ANGLE := 22.0
const CARRY_DURATION := 2.5
const BLADE_SPIN_RATE := 16.0 ## rad/s when blowing
const SHROUD_SIZE := Vector3(1.16, 1.16, 0.86)
const MOUTH_Z := -0.45

var wind_cone: WindCone

var _blades: Node3D
var _collar_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _carry_timer := 0.0
var _rig_built := false
var _wind_vfx := {}
var _carry_kind: StringName = &""


func _init() -> void:
	toy_mass = 45.0
	carryable = true
	magnetic = true
	max_scoops = 0
	buoyant = false
	carry_offset = Vector3(0.0, -0.35, -1.9)


func _ready() -> void:
	_build_rig()
	super._ready()


func _build_rig() -> void:
	if _rig_built:
		return
	_rig_built = true

	var body_col := CollisionShape3D.new()
	body_col.name = &"BodyShape"
	var box := BoxShape3D.new()
	box.size = SHROUD_SIZE
	body_col.shape = box
	body_col.position = Vector3(0.0, SHROUD_SIZE.y * 0.5, 0.0)
	add_child(body_col)

	visual_root = Node3D.new()
	visual_root.name = &"Visual"
	add_child(visual_root)

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.24, 0.28, 0.33)
	steel_mat.roughness = 0.65

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.86, 0.64, 0.14)
	trim_mat.roughness = 0.58

	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.46, 0.50, 0.55)
	blade_mat.roughness = 0.52

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(0.60, 0.72, 0.78)
	_ring_mat.roughness = 0.45

	var cy := SHROUD_SIZE.y * 0.52
	var half_w := SHROUD_SIZE.x * 0.5
	var wall_t := 0.12
	var depth := SHROUD_SIZE.z

	# Outer steel shroud walls (open front -Z, grilled rear +Z)
	var top := _make_box(Vector3(SHROUD_SIZE.x, wall_t, depth), steel_mat)
	top.position = Vector3(0.0, SHROUD_SIZE.y - wall_t * 0.5, 0.0)
	visual_root.add_child(top)

	var bot := _make_box(Vector3(SHROUD_SIZE.x, wall_t, depth), steel_mat)
	bot.position = Vector3(0.0, wall_t * 0.5, 0.0)
	visual_root.add_child(bot)

	for sx in [-1.0, 1.0]:
		var side := _make_box(Vector3(wall_t, SHROUD_SIZE.y - wall_t * 2.0, depth), steel_mat)
		side.position = Vector3(sx * (half_w - wall_t * 0.5), cy, 0.0)
		visual_root.add_child(side)

		# Heavy bottom skid rails
		var skid := _make_box(Vector3(0.18, 0.08, depth + 0.16), steel_mat)
		skid.position = Vector3(sx * (half_w - 0.14), 0.04, 0.0)
		visual_root.add_child(skid)

		# Hazard yellow corner stripes on the exhaust mouth (-Z)
		var stripe := _make_box(Vector3(0.14, SHROUD_SIZE.y * 0.65, 0.06), trim_mat)
		stripe.position = Vector3(sx * (half_w - 0.06), cy, -depth * 0.5 + 0.02)
		visual_root.add_child(stripe)

	# Exhaust airflow collar ring facing -Z
	_collar_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.50
	torus.rings = 16
	torus.ring_segments = 8
	_collar_mesh.mesh = torus
	_collar_mesh.material_override = _ring_mat
	_collar_mesh.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_collar_mesh.position = Vector3(0.0, cy, -depth * 0.5 + 0.04)
	visual_root.add_child(_collar_mesh)

	# Rear intake safety bars (+Z)
	for i in 3:
		var bar := _make_box(Vector3(SHROUD_SIZE.x - 0.16, 0.05, 0.05), steel_mat)
		bar.position = Vector3(0.0, 0.28 + float(i) * 0.30, depth * 0.5 - 0.05)
		visual_root.add_child(bar)

	# Rotating fan blades and central hub
	_blades = Node3D.new()
	_blades.name = &"Blades"
	_blades.position = Vector3(0.0, cy, -0.06)
	visual_root.add_child(_blades)

	var hub := MeshInstance3D.new()
	var hub_mesh := CylinderMesh.new()
	hub_mesh.top_radius = 0.12
	hub_mesh.bottom_radius = 0.14
	hub_mesh.height = 0.22
	hub_mesh.radial_segments = 8
	hub.mesh = hub_mesh
	hub.material_override = steel_mat
	hub.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_blades.add_child(hub)

	for i in 4:
		var pivot := Node3D.new()
		pivot.rotation = Vector3(0.0, 0.0, float(i) * (TAU / 4.0))
		var blade := _make_box(Vector3(0.14, 0.40, 0.03), blade_mat)
		blade.position = Vector3(0.0, 0.26, 0.0)
		blade.rotation = Vector3(0.0, 0.38, 0.0)
		pivot.add_child(blade)
		_blades.add_child(pivot)

	vfx_root = Node3D.new()
	vfx_root.name = &"Vfx"
	add_child(vfx_root)

	wind_cone = WindCone.new()
	wind_cone.name = &"WindCone"
	wind_cone.strength = FAN_STRENGTH
	wind_cone.length = FAN_LENGTH
	wind_cone.angle = FAN_ANGLE
	wind_cone.position = Vector3(0.0, cy, MOUTH_Z)
	add_child(wind_cone)


func _apply_mode() -> void:
	super._apply_mode()
	# Rebind after ToyProp._enforce_cel_materials() duplicates StandardMaterial3Ds.
	if _collar_mesh != null and _collar_mesh.material_override is StandardMaterial3D:
		_ring_mat = _collar_mesh.material_override as StandardMaterial3D
	if wind_cone == null:
		return
	if proxy_mode or depleted:
		wind_cone.blowing = false
		wind_cone.carry = {}
		_carry_timer = 0.0
		_update_carry_visual({})
	else:
		wind_cone.blowing = not is_held()
	if is_vfx_live() and _wind_vfx.is_empty() and vfx_root != null:
		_wind_vfx = ElementalVfx.attach_wind_fan_vfx(vfx_root, Vector3(0.0, SHROUD_SIZE.y * 0.52, MOUTH_Z))
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if _wind_vfx.is_empty() or wind_cone == null:
		return
	var blowing_live := wind_cone.blowing and is_vfx_live()
	ElementalVfx.set_emitters([_wind_vfx.airflow], blowing_live)
	for kind: StringName in _wind_vfx.carry:
		ElementalVfx.set_emitters(_wind_vfx.carry[kind], blowing_live and kind == _carry_kind)


func _deplete() -> void:
	if wind_cone != null:
		wind_cone.blowing = false
		wind_cone.carry = {}
	super._deplete()


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	if wind_cone == null or not ToyProp.has_reactive_chemistry(mat, st):
		return
	var loaded := {}
	for key in [&"temperature", &"fire_strength", &"frost", &"oil", &"wetness", &"charge"]:
		if st.has(key) or st.has(String(key)):
			loaded[String(key)] = ToyProp.chem_field(st, key, 0.0)
	if mat == Mat.FUEL:
		loaded["oil"] = maxf(float(loaded.get("oil", 0.0)), 1.0)
	if mat == Mat.WATER:
		loaded["wetness"] = maxf(float(loaded.get("wetness", 0.0)), 1.0)
	if loaded.is_empty():
		return
	wind_cone.carry = loaded
	_carry_timer = CARRY_DURATION
	_update_carry_visual(loaded)


func _tick_live(dt: float) -> void:
	if wind_cone == null:
		return
	if _carry_timer > 0.0:
		_carry_timer = maxf(0.0, _carry_timer - dt)
		if _carry_timer <= 0.0:
			wind_cone.carry = {}
			_update_carry_visual({})
	wind_cone.blowing = not proxy_mode and not depleted and not is_held()
	if wind_cone.blowing and _blades != null:
		_blades.rotate_z(dt * BLADE_SPIN_RATE)
	_sync_vfx_state()


func _update_carry_visual(loaded: Dictionary) -> void:
	var temp := float(loaded.get("temperature", 20.0))
	var col := Color(0.55, 0.80, 1.0)
	_carry_kind = &""
	if loaded.is_empty():
		pass
	elif temp >= 200.0 or float(loaded.get("fire_strength", 0.0)) >= 0.3:
		_carry_kind = &"fire"
		col = Color(1.0, 0.42, 0.08)
	elif float(loaded.get("frost", 0.0)) > 0.3 or temp <= 0.0:
		_carry_kind = &"frost"
		col = Color(0.45, 0.88, 1.0)
	elif float(loaded.get("charge", 0.0)) >= 0.3:
		_carry_kind = &"charge"
		col = Color(0.25, 0.95, 1.0)
	elif float(loaded.get("oil", 0.0)) >= 0.2:
		_carry_kind = &"oil"
		col = Color(0.72, 0.48, 0.14)
	elif float(loaded.get("wetness", 0.0)) >= 0.5:
		_carry_kind = &"water"
		col = Color(0.28, 0.65, 1.0)
	if not _wind_vfx.is_empty():
		ElementalVfx.tint_airflow(_wind_vfx.airflow, Color.WHITE if loaded.is_empty() else col.lerp(Color.WHITE, 0.55))
		_sync_vfx_state()
	if _ring_mat == null:
		return
	_ring_mat.emission_enabled = not loaded.is_empty()
	if not loaded.is_empty():
		_ring_mat.emission = col
		_ring_mat.emission_energy_multiplier = 1.8


static func _make_box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	return mi
