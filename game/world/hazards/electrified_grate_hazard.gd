class_name ElectrifiedGrateHazard
extends WorldHazard
## 3.0 x 2.6 m electrified steel grate with narrow vertical bar colliders leaving real 0.331 m clear openings
## (including a clear gap dead-center at x = 0.0 for E LOS & sprayer projectiles).
## Blocks the 0.70 m player capsule while keeping Layer-1 and Layer-6 openings clear between bars.
## Unlimited Charge siphon source; each scoop discharges the grate for 6.0 s.

const FRAME_W := 3.0
const FENCE := preload("res://game/world/models/iron_fence.glb")
const FRAME_H := 2.6
const FRAME_D := 0.14
const POST_W := 0.10
const RAIL_H := 0.12
const BAR_W := 0.08
const BAR_COUNT := 6 ## 6 interior bars + 2 outer posts = 7 x 0.331 m openings across 2.80 m inner span
const BAR_GAP := (FRAME_W - POST_W * 2.0 - BAR_W * float(BAR_COUNT)) / float(BAR_COUNT + 1) ## ~0.331 m clear gap, open at x = 0.0
const TICK_EVERY := 0.25 ## 4 Hz shock check
const DISCHARGE_DURATION := 6.0
const SHOCK_DAMAGE := 12.0
const SHOCK_KNOCKBACK := 9.0
const SHOCK_COOLDOWN := 1.0
const RUBBER_SAFE_RADIUS := 1.2
const SCOOP_AMOUNT := 16

var discharge_timer := 0.0

var _bar_body: StaticBody3D
var _shock_area: Area3D
var _coil_meshes: Array[MeshInstance3D] = []
var _arc_mat: StandardMaterial3D
var _arc_light: OmniLight3D
var _elec_vfx := {}
var _tick_clock := 0.0
var _shock_cd := {} ## player instance_id -> remaining cooldown seconds


func _init() -> void:
	max_scoops = -1


func mark_cleared() -> void:
	if _bar_body != null:
		_bar_body.collision_layer = 0
		_set_shapes_disabled(_bar_body, true)
	if _shock_area != null:
		_shock_area.collision_mask = 0
		_shock_area.monitoring = false
		_set_shapes_disabled(_shock_area, true)
	super.mark_cleared()


func _apply_mode() -> void:
	super._apply_mode()
	# Rebind shared ref to the cel-safe duplicated material created by WorldHazard._apply_mode().
	if not _coil_meshes.is_empty() and _coil_meshes[0].material_override is StandardMaterial3D:
		_arc_mat = _coil_meshes[0].material_override as StandardMaterial3D
		for mi in _coil_meshes:
			mi.material_override = _arc_mat
	var live := not proxy_mode and not cleared_flag
	if _bar_body != null:
		_bar_body.collision_layer = 1 if live else 0
		_bar_body.collision_mask = 0
		_set_shapes_disabled(_bar_body, not live)
	if _shock_area != null:
		_shock_area.collision_layer = 0
		_shock_area.collision_mask = 2 if live else 0
		_shock_area.monitoring = live
		_shock_area.monitorable = false
		_set_shapes_disabled(_shock_area, not live)
	if live and _elec_vfx.is_empty():
		_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.GRATE,
			"origin": Vector3(0.0, FRAME_H * 0.5, 0.0), "box_extents": Vector3(FRAME_W * 0.46, FRAME_H * 0.42, 0.10),
			"spark_amount": 22})
	_update_charge_visuals()


func _build_visuals() -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.22, 0.25, 0.30)
	steel_mat.roughness = 0.60

	_arc_mat = StandardMaterial3D.new()
	_arc_mat.albedo_color = Color(0.22, 0.88, 1.0)
	_arc_mat.emission_enabled = true
	_arc_mat.emission = Color(0.18, 0.88, 1.0)
	_arc_mat.emission_energy_multiplier = 2.4
	_arc_mat.roughness = 0.35

	_bar_body = StaticBody3D.new()
	_bar_body.name = &"BarBody"
	_bar_body.collision_layer = 1
	_bar_body.collision_mask = 0
	add_child(_bar_body)

	# Outer vertical side posts (inner faces at x = -1.40 and +1.40)
	for sx in [-1.0, 1.0]:
		var px := float(sx) * (FRAME_W * 0.5 - POST_W * 0.5)
		_add_frame_piece(Vector3(POST_W, FRAME_H, FRAME_D), Vector3(px, FRAME_H * 0.5, 0.0), steel_mat, false)

	# Top and bottom horizontal rails
	_add_frame_piece(Vector3(FRAME_W, RAIL_H, FRAME_D), Vector3(0.0, FRAME_H - RAIL_H * 0.5, 0.0), steel_mat)
	_add_frame_piece(Vector3(FRAME_W, RAIL_H, FRAME_D), Vector3(0.0, RAIL_H * 0.5, 0.0), steel_mat)

	# 6 interior vertical bars evenly spaced with 7 clear openings of ~0.331 m (dead-center gap at x = 0.0).
	var inner_h := FRAME_H - RAIL_H * 2.0
	var pitch := BAR_W + BAR_GAP
	for i in BAR_COUNT:
		var bx := (float(i) - float(BAR_COUNT - 1) * 0.5) * pitch
		_add_frame_piece(Vector3(BAR_W, inner_h, 0.08), Vector3(bx, FRAME_H * 0.5, 0.0), steel_mat, false)

	# The fence's 8 pickets (at +/-0.25..1.75 of a 4 m model) land on the 2 posts and 6 bar colliders.
	var post_x := FRAME_W * 0.5 - POST_W * 0.5
	var fence := PropModel.make(FENCE, Vector3(4.0 * post_x / 1.75, FRAME_H, FRAME_D))
	PropModel.paint(fence, steel_mat.albedo_color)
	visual_root.add_child(fence)

	# Glowing insulator coils along the top & mid bar mounts
	for sx in [-1.15, 0.0, 1.15]:
		var coil := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.06
		torus.outer_radius = 0.11
		torus.rings = 10
		torus.ring_segments = 6
		coil.mesh = torus
		coil.material_override = _arc_mat
		coil.position = Vector3(sx, FRAME_H - RAIL_H - 0.04, 0.0)
		visual_root.add_child(coil)
		_coil_meshes.append(coil)

	_arc_light = OmniLight3D.new()
	_arc_light.name = &"GrateArcGlow"
	_arc_light.light_color = Color(0.24, 0.90, 1.0)
	_arc_light.light_energy = 1.8
	_arc_light.omni_range = 6.0
	_arc_light.shadow_enabled = false
	_arc_light.position = Vector3(0.0, FRAME_H * 0.55, 0.0)
	vfx_root.add_child(_arc_light)

	# Layer 5 SiphonArea for Charge siphoning (Layer 6 HitBody shapes match the individual bars/posts in _add_frame_piece)
	if siphon_area != null:
		var s_col := CollisionShape3D.new()
		var s_box := BoxShape3D.new()
		s_box.size = Vector3(FRAME_W, FRAME_H, 0.65)
		s_col.shape = s_box
		s_col.position = Vector3(0.0, FRAME_H * 0.5, 0.0)
		siphon_area.add_child(s_col)

	# Shock contact Area3D covering both faces of the grate
	_shock_area = Area3D.new()
	_shock_area.name = &"ShockArea"
	_shock_area.collision_layer = 0
	_shock_area.collision_mask = 2
	var shock_col := CollisionShape3D.new()
	var shock_box := BoxShape3D.new()
	shock_box.size = Vector3(FRAME_W + 0.12, FRAME_H, 0.90)
	shock_col.shape = shock_box
	shock_col.position = Vector3(0.0, FRAME_H * 0.5, 0.0)
	_shock_area.add_child(shock_col)
	add_child(_shock_area)


func _add_frame_piece(size: Vector3, pos: Vector3, mat: Material, visible_box := true) -> void:
	if visible_box:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		visual_root.add_child(mi)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	_bar_body.add_child(col)

	if hit_body != null:
		var hcol := CollisionShape3D.new()
		var hbox := BoxShape3D.new()
		hbox.size = size
		hcol.shape = hbox
		hcol.position = pos
		hit_body.add_child(hcol)


func _tick_live(dt: float) -> void:
	if discharge_timer > 0.0:
		discharge_timer = maxf(0.0, discharge_timer - dt)
		_update_charge_visuals()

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

	if discharge_timer > 0.0 or _shock_area == null or not _shock_area.monitoring:
		return

	var normal := global_basis.z.normalized()
	for body in _shock_area.get_overlapping_bodies():
		if not (body is Player):
			continue
		var p := body as Player
		if not is_instance_valid(p) or p.is_queued_for_deletion() or p.state == Player.DEAD:
			continue
		var pid := p.get_instance_id()
		if _shock_cd.has(pid) or _is_insulated(p):
			continue
		_shock_cd[pid] = SHOCK_COOLDOWN
		p.release_climb()
		var side := (p.global_position - global_position).dot(normal)
		var push_dir := normal if side >= 0.0 else -normal
		p.velocity.x = push_dir.x * SHOCK_KNOCKBACK
		p.velocity.z = push_dir.z * SHOCK_KNOCKBACK
		p.velocity.y = maxf(p.velocity.y, 2.5)
		p.hurt(SHOCK_DAMAGE, Wounds.SHOCK)
		if p.chem != null:
			p.chem.add(&"charged", 1.0)


func _is_insulated(p: Player) -> bool:
	var under := p.floor_contact()
	if not under.is_empty():
		var s := Surface.read(city, under.get("collider"), -1, under.get("position", p.global_position))
		if int(s.get("material", -1)) == Mat.RUBBER:
			return true
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"rubber_toy"):
			if not is_instance_valid(node) or node.is_queued_for_deletion() or not (node is Node3D):
				continue
			if bool(node.get(&"depleted")) or bool(node.get(&"proxy_mode")):
				continue
			var delta := p.global_position - (node as Node3D).global_position
			if Vector2(delta.x, delta.z).length() <= RUBBER_SAFE_RADIUS and absf(delta.y) <= RUBBER_SAFE_RADIUS:
				return true
	return false


func _update_charge_visuals() -> void:
	var live_charge := discharge_timer <= 0.0 and not proxy_mode and not cleared_flag
	if _arc_mat != null:
		_arc_mat.emission_enabled = live_charge
		_arc_mat.albedo_color = Color(0.22, 0.88, 1.0) if live_charge else Color(0.26, 0.34, 0.38)
	if _arc_light != null:
		_arc_light.visible = live_charge
	if not _elec_vfx.is_empty():
		var live := not proxy_mode and not cleared_flag
		var warning := live and discharge_timer > 0.0 and discharge_timer <= 1.0
		var arcing := live_charge or warning
		var rig: ElectricArcRig = _elec_vfx.arc_rig
		rig.sputter_ratio = clampf(discharge_timer, 0.15, 1.0) if warning else 0.0
		if rig.active != arcing:
			rig.active = arcing
		ElementalVfx.set_emitters(_elec_vfx.emitters, arcing)
		ElementalVfx.set_emitters_rate(_elec_vfx.emitters, 1.0, 0.35 if warning else 1.0)


func _siphon_payload() -> Dictionary:
	discharge_timer = DISCHARGE_DURATION
	_update_charge_visuals()
	return {
		"material": Mat.RUBBLE,
		"state": {"charge": 1.0},
		"amount": SCOOP_AMOUNT,
	}
