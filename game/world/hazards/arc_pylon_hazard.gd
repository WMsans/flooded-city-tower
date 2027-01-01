class_name ArcPylonHazard
extends WorldHazard
## High-voltage industrial Tesla coil pylon. Unlimited Charge siphon source.
## Shocks uninsulated players within 3.5 m, energizes rubber pads & nearby steel, and ignites adjacent volatile toys.

const PYLON_HEIGHT := 2.4
const PYLON_RADIUS := 0.65
const SHOCK_RADIUS := 3.5
const RUBBER_SAFE_RADIUS := 1.2
const FUEL_IGNITE_RADIUS := 2.0
const TICK_EVERY := 0.25 ## 4 Hz live update
const SHOCK_DAMAGE := 14.0
const SHOCK_KNOCKBACK := 11.0
const SHOCK_COOLDOWN := 1.2
const SCOOP_AMOUNT := 16

const PROBE_DIRS: Array[Vector3] = [
	Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
	Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071),
	Vector3(0.7071, 0, -0.7071), Vector3(-0.7071, 0, -0.7071),
	Vector3.DOWN,
]

var _tick_clock := 0.0
var _shock_cd := {} ## player instance_id -> remaining cooldown seconds
var _arc_light: OmniLight3D
var _elec_vfx := {}
var _pulse_clock := 0.0


func _init() -> void:
	max_scoops = -1


func _build_visuals() -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.24, 0.27, 0.31)
	steel_mat.roughness = 0.62

	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.68, 0.39, 0.22)
	copper_mat.roughness = 0.58

	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.albedo_color = Color(0.22, 0.90, 1.0)
	cyan_mat.emission_enabled = true
	cyan_mat.emission = Color(0.18, 0.88, 1.0)
	cyan_mat.emission_energy_multiplier = 2.6
	cyan_mat.roughness = 0.35

	# Heavy steel base
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.48
	base_mesh.bottom_radius = 0.64
	base_mesh.height = 0.38
	base_mesh.radial_segments = 8
	base.mesh = base_mesh
	base.material_override = steel_mat
	base.position = Vector3(0.0, 0.19, 0.0)
	visual_root.add_child(base)

	# Copper coil core mast
	var mast := MeshInstance3D.new()
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.22
	mast_mesh.bottom_radius = 0.30
	mast_mesh.height = 1.65
	mast_mesh.radial_segments = 10
	mast.mesh = mast_mesh
	mast.material_override = copper_mat
	mast.position = Vector3(0.0, 1.15, 0.0)
	visual_root.add_child(mast)

	# Cyan glowing rings
	for i in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.28 + float(i) * 0.05
		torus.outer_radius = 0.42 + float(i) * 0.05
		torus.rings = 12
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = cyan_mat
		ring.position = Vector3(0.0, 0.90 + float(i) * 0.46, 0.0)
		visual_root.add_child(ring)

	# Top collector sphere
	var crown := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.34
	ball.height = 0.68
	ball.radial_segments = 10
	ball.rings = 6
	crown.mesh = ball
	crown.material_override = cyan_mat
	crown.position = Vector3(0.0, PYLON_HEIGHT - 0.28, 0.0)
	visual_root.add_child(crown)

	_arc_light = OmniLight3D.new()
	_arc_light.name = &"ArcGlow"
	_arc_light.light_color = Color(0.25, 0.90, 1.0)
	_arc_light.light_energy = 2.0
	_arc_light.omni_range = 6.5
	_arc_light.shadow_enabled = false
	_arc_light.position = Vector3(0.0, PYLON_HEIGHT - 0.25, 0.0)
	vfx_root.add_child(_arc_light)

	# Colliders for HitBody (Layer 6) and SiphonArea (Layer 5)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = PYLON_RADIUS
	cyl.height = PYLON_HEIGHT
	col.shape = cyl
	col.position = Vector3(0.0, PYLON_HEIGHT * 0.5, 0.0)
	hit_body.add_child(col)

	if siphon_area != null:
		var s_col := CollisionShape3D.new()
		var s_cyl := CylinderShape3D.new()
		s_cyl.radius = PYLON_RADIUS + 0.15
		s_cyl.height = PYLON_HEIGHT
		s_col.shape = s_cyl
		s_col.position = Vector3(0.0, PYLON_HEIGHT * 0.5, 0.0)
		siphon_area.add_child(s_col)


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or cleared_flag:
		return
	if _elec_vfx.is_empty():
		_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.PYLON,
			"origin": Vector3(0.0, PYLON_HEIGHT - 0.35, 0.0), "spark_radius": 0.65, "spark_amount": 20})
	_elec_vfx.arc_rig.active = true
	ElementalVfx.set_emitters(_elec_vfx.emitters, true)


func _tick_live(dt: float) -> void:
	_pulse_clock += dt
	if _arc_light != null:
		_arc_light.light_energy = 2.0 + 0.5 * sin(_pulse_clock * 23.0) * sin(_pulse_clock * 7.0)
	_tick_clock -= dt
	if _tick_clock > 0.0:
		return
	var step := TICK_EVERY
	_tick_clock = TICK_EVERY

	var expired: Array = []
	for pid in _shock_cd.keys():
		var rem := float(_shock_cd[pid]) - step
		if rem <= 0.0:
			expired.append(pid)
		else:
			_shock_cd[pid] = rem
	for pid in expired:
		_shock_cd.erase(pid)

	for p in _players_within(SHOCK_RADIUS):
		var pid := p.get_instance_id()
		if _shock_cd.has(pid) or _is_insulated(p):
			continue
		_shock_cd[pid] = SHOCK_COOLDOWN
		p.release_climb()
		var away := p.global_position - global_position
		away.y = 0.0
		if away.length_squared() < 0.001:
			away = Vector3.RIGHT
		var dir := away.normalized()
		p.velocity.x = dir.x * SHOCK_KNOCKBACK
		p.velocity.z = dir.z * SHOCK_KNOCKBACK
		p.velocity.y = maxf(p.velocity.y, 3.5)
		p.hurt(SHOCK_DAMAGE, Wounds.SHOCK)
		if p.chem != null:
			p.chem.add(&"charged", 1.0)

	_energize_nearby_toys()
	_energize_nearby_steel()


func _is_insulated(p: Player) -> bool:
	var under := p.floor_contact()
	if not under.is_empty():
		var s := Surface.read(city, under.get("collider"), -1, under.get("position", p.global_position))
		if int(s.get("material", -1)) == Mat.RUBBER:
			return true
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"rubber_toy"):
			if node is RubberBumperToy:
				var pad := node as RubberBumperToy
				if not pad.depleted and not pad.proxy_mode:
					var delta := p.global_position - pad.global_position
					if Vector2(delta.x, delta.z).length() <= RUBBER_SAFE_RADIUS and absf(delta.y) <= RUBBER_SAFE_RADIUS:
						return true
	return false


func _energize_nearby_toys() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"rubber_toy"):
		if node is RubberBumperToy:
			var pad := node as RubberBumperToy
			if not pad.depleted and not pad.proxy_mode and pad.global_position.distance_to(global_position) <= SHOCK_RADIUS:
				pad.charge(RubberBumperToy.CHARGE_LIFE)
	for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not node.has_method(&"ignite") or not (node is Node3D):
			continue
		if bool(node.get(&"depleted")) or bool(node.get(&"proxy_mode")):
			continue
		if (node as Node3D).global_position.distance_to(global_position) < FUEL_IGNITE_RADIUS:
			node.call(&"ignite", 0.25)


func _energize_nearby_steel() -> void:
	if not is_instance_valid(city.world):
		return
	var origin := global_position + Vector3.UP * 0.65
	for dir in PROBE_DIRS:
		var hit := city.world.raycast(origin, dir, SHOCK_RADIUS)
		if hit.is_empty():
			continue
		var mat := int(hit.get("material", -1))
		if mat == Mat.STEEL or mat == Mat.RUSTED_STEEL:
			var hit_pos: Vector3 = hit.position
			city.world.add_element_sphere(hit_pos, 1.2, {"charge": 1.0}, 0.8, 20.0)


func _siphon_payload() -> Dictionary:
	return {
		"material": Mat.RUBBLE,
		"state": {"charge": 1.0},
		"amount": SCOOP_AMOUNT,
	}
