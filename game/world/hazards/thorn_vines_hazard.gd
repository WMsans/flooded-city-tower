class_name ThornVinesHazard
extends WorldHazard
## Spiky crimson/violet thorn vine patch conforming to floors, doorways, or climbing walls.
## Hurts and knocks back touching players; burns to ash on fire, turns brittle on frost, and shatters on blasts.

const EXTENTS := Vector3(2.4, 1.1, 2.4)
const TICK_EVERY := 0.1 ## 10 Hz contact check
const CHEM_EVERY := 0.5 ## 2 Hz ambient voxel chemistry check
const ENTRY_BURST := 12.0
const ENTRY_COOLDOWN := 1.0
const DPS := 8.0
const KNOCKBACK := 6.5
const BURN_DURATION := 0.6
const BLAST_PAD := 1.5
const PLAYER_AND_TOY_MASK := 6

var brittle := false
var ignited := false

var _hazard_area: Area3D
var _tick_clock := 0.0
var _chem_clock := 0.0
var _burn_left := 0.0
var _inside_players := {} ## player instance_id -> true
var _entry_cd := {} ## player instance_id -> remaining seconds
var _vine_mats: Array[StandardMaterial3D] = []
var _base_albedos: Array[Color] = []
var _aligned_root: Node3D
var _hit_shape: CollisionShape3D
var _area_shape: CollisionShape3D
var _vfx_aligned: Node3D
var _vfx := {}


func _init() -> void:
	max_scoops = 0


func mark_cleared() -> void:
	if _hazard_area != null:
		_hazard_area.collision_mask = 0
		_hazard_area.monitoring = false
		_set_shapes_disabled(_hazard_area, true)
	super.mark_cleared()


func _exit_tree() -> void:
	if is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)


func _apply_mode() -> void:
	super._apply_mode()
	_apply_surface_alignment()
	_collect_vine_mats()
	var live := not proxy_mode and not cleared_flag
	if _hazard_area != null:
		_hazard_area.collision_layer = 0
		_hazard_area.collision_mask = PLAYER_AND_TOY_MASK if live else 0
		_hazard_area.monitoring = live
		_hazard_area.monitorable = false
		_set_shapes_disabled(_hazard_area, not live)
		if live and not _hazard_area.body_entered.is_connected(_on_body_entered):
			_hazard_area.body_entered.connect(_on_body_entered)
	if live and is_instance_valid(city) and is_instance_valid(city.world):
		if not city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.connect(_on_exploded)
	elif is_instance_valid(city) and is_instance_valid(city.world):
		if city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.disconnect(_on_exploded)
	if live and _vfx.is_empty():
		_vfx = ElementalVfx.attach_thorn_vines_vfx(_vfx_aligned)
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if _vfx.is_empty():
		return
	var live := not proxy_mode and not cleared_flag
	ElementalVfx.set_emitters([_vfx.spores], live and not ignited and not brittle)
	ElementalVfx.set_emitters(_vfx.burn_emitters, live and ignited)
	ElementalVfx.set_emitters(_vfx.brittle_emitters, live and brittle and not ignited)


func _build_visuals() -> void:
	var align := _surface_basis()

	_aligned_root = Node3D.new()
	_aligned_root.name = &"Aligned"
	_aligned_root.transform = Transform3D(align, Vector3.ZERO)
	visual_root.add_child(_aligned_root)

	_vfx_aligned = Node3D.new()
	_vfx_aligned.name = &"Aligned"
	vfx_root.add_child(_vfx_aligned)

	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.24, 0.06, 0.16)
	stem_mat.roughness = 0.72

	var barb_mat := StandardMaterial3D.new()
	barb_mat.albedo_color = Color(0.58, 0.11, 0.24)
	barb_mat.roughness = 0.55

	# Clustered arching thorny stems
	var rng := RandomNumberGenerator.new()
	rng.seed = 41709
	for i in 12:
		var angle := (float(i) / 12.0) * TAU + rng.randf_range(-0.22, 0.22)
		var dist := rng.randf_range(0.18, 0.92)
		var base := Vector3(cos(angle) * dist, 0.16, sin(angle) * dist)
		var stem := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.045
		cyl.bottom_radius = 0.10
		cyl.height = rng.randf_range(0.75, 1.25)
		cyl.radial_segments = 5
		stem.mesh = cyl
		stem.material_override = stem_mat
		var tilt := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, rng.randf_range(0.45, 0.95))
		stem.transform = Transform3D(tilt, base + tilt.y * (cyl.height * 0.28))
		_aligned_root.add_child(stem)

		# Barb cones along each stem
		for b in 3:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.065
			cm.height = 0.24
			cm.radial_segments = 4
			cone.mesh = cm
			cone.material_override = barb_mat
			var along := (float(b) - 0.5) * 0.28
			var side := Basis(Vector3.UP, float(b) * 2.1 + angle) * Basis(Vector3.RIGHT, 1.15)
			cone.transform = Transform3D(side, Vector3(0.0, along, 0.0) + side.y * 0.12)
			stem.add_child(cone)

	# Solid low mound center
	var mound := MeshInstance3D.new()
	var ms := SphereMesh.new()
	ms.radius = 0.95
	ms.height = 0.72
	ms.radial_segments = 7
	ms.rings = 3
	mound.mesh = ms
	mound.material_override = stem_mat
	mound.position = Vector3(0.0, 0.18, 0.0)
	_aligned_root.add_child(mound)

	# Shapes for hit_body (Layer 6 shots) and hazard_area (Player / Toy overlap)
	_hit_shape = CollisionShape3D.new()
	var hit_box := BoxShape3D.new()
	hit_box.size = EXTENTS
	_hit_shape.shape = hit_box
	hit_body.add_child(_hit_shape)

	_hazard_area = Area3D.new()
	_hazard_area.name = &"HazardArea"
	_hazard_area.collision_layer = 0
	_hazard_area.collision_mask = PLAYER_AND_TOY_MASK
	add_child(_hazard_area)
	_area_shape = CollisionShape3D.new()
	var area_box := BoxShape3D.new()
	area_box.size = EXTENTS
	_area_shape.shape = area_box
	_hazard_area.add_child(_area_shape)
	_apply_surface_alignment()


func _tick_live(dt: float) -> void:
	if ignited:
		_burn_left -= dt
		var progress := 1.0 - clampf(_burn_left / BURN_DURATION, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(progress * TAU * 8.0)
		for mat in _vine_mats:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.36, 0.06)
			mat.emission_energy_multiplier = 1.0 + 3.0 * pulse
		if _burn_left <= 0.0:
			mark_cleared()
		return

	_tick_clock -= dt
	if _tick_clock <= 0.0:
		_tick_clock = TICK_EVERY
		_tick_contacts(TICK_EVERY)

	_chem_clock -= dt
	if _chem_clock <= 0.0:
		_chem_clock = CHEM_EVERY
		_check_ambient_chemistry()


func _tick_contacts(step: float) -> void:
	var expired: Array = []
	for pid in _entry_cd.keys():
		var rem := float(_entry_cd[pid]) - step
		if rem <= 0.0:
			expired.append(pid)
		else:
			_entry_cd[pid] = rem
	for pid in expired:
		_entry_cd.erase(pid)

	if _hazard_area == null or not _hazard_area.monitoring:
		return
	var current_inside := {}
	for body in _hazard_area.get_overlapping_bodies():
		if not (body is Player):
			continue
		var p := body as Player
		if not is_instance_valid(p) or p.is_queued_for_deletion() or p.state == Player.DEAD:
			continue
		if brittle:
			mark_cleared()
			return
		var pid := p.get_instance_id()
		current_inside[pid] = true
		var dmg := DPS * step
		if not _inside_players.has(pid) and not _entry_cd.has(pid):
			dmg += ENTRY_BURST
			_entry_cd[pid] = ENTRY_COOLDOWN
		p.release_climb()
		var away := p.global_position - global_position
		if absf(surface_normal.y) < 0.7:
			# Wall/doorway vines: shove outward along normal + slight upward bias.
			var push := (surface_normal + Vector3.UP * 0.25).normalized()
			p.velocity = push * KNOCKBACK
		else:
			away.y = 0.0
			if away.length_squared() < 0.001:
				away = Vector3.RIGHT
			var dir := away.normalized()
			p.velocity.x = dir.x * KNOCKBACK
			p.velocity.z = dir.z * KNOCKBACK
			if p.velocity.y < 2.2:
				p.velocity.y = 2.2
		p.hurt(dmg, Wounds.POISON)
	_inside_players = current_inside


func _on_body_entered(body: Node) -> void:
	if proxy_mode or cleared_flag or not brittle:
		return
	if body is Player or body is RigidBody3D:
		mark_cleared()


func _check_ambient_chemistry() -> void:
	if not is_instance_valid(city) or not is_instance_valid(city.world):
		return
	var align := global_basis * _surface_basis()
	var nrm := surface_normal
	var probes: Array[Vector3] = [
		global_position + nrm * 0.35,
		global_position - nrm * 0.2,
		global_position + align.x * 0.9 + nrm * 0.35,
		global_position - align.x * 0.9 + nrm * 0.35,
		global_position + align.z * 0.9 + nrm * 0.35,
		global_position - align.z * 0.9 + nrm * 0.35,
	]
	for pt in probes:
		var chem := city.world.get_chemistry(pt)
		var temp := float(chem.get("temperature", 20.0))
		var fire := float(chem.get("fire_strength", 0.0))
		var frost := float(chem.get("frost", 0.0))
		if bool(chem.get("burning", false)) or temp >= 250.0 or fire >= 0.3:
			_ignite()
			return
		if frost >= 0.4 or temp <= 0.0:
			_make_brittle()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	if brittle:
		mark_cleared()
		return
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	if temp >= 250.0 or fire >= 0.3:
		_ignite()
	elif frost >= 0.4 or temp <= 0.0:
		_make_brittle()


func _on_exploded(center: Vector3, radius: float, _res: Dictionary) -> void:
	if proxy_mode or cleared_flag:
		return
	if global_position.distance_to(center) <= radius + BLAST_PAD:
		mark_cleared()


func _ignite() -> void:
	if ignited or cleared_flag:
		return
	ignited = true
	_burn_left = BURN_DURATION
	_sync_vfx_state()


func _make_brittle() -> void:
	if brittle or cleared_flag:
		return
	brittle = true
	_sync_vfx_state()
	for i in _vine_mats.size():
		var mat := _vine_mats[i]
		var base := _base_albedos[i] if i < _base_albedos.size() else mat.albedo_color
		mat.albedo_color = base.lerp(Color(0.76, 0.90, 1.0), 0.72)
		mat.emission_enabled = true
		mat.emission = Color(0.55, 0.80, 1.0)
		mat.emission_energy_multiplier = 0.35


func _collect_vine_mats() -> void:
	_vine_mats.clear()
	_base_albedos.clear()
	if visual_root == null:
		return
	var seen := {}
	var stack: Array[Node] = [visual_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mat != null and not seen.has(mat):
				seen[mat] = true
				_vine_mats.append(mat)
				_base_albedos.append(mat.albedo_color)
		for child in node.get_children():
			stack.append(child)


func _apply_surface_alignment() -> void:
	var align := _surface_basis()
	var xform := Transform3D(align, align * Vector3(0.0, EXTENTS.y * 0.5, 0.0))
	if _aligned_root != null:
		_aligned_root.transform = Transform3D(align, Vector3.ZERO)
	if _vfx_aligned != null:
		_vfx_aligned.transform = Transform3D(align, Vector3.ZERO)
	if _hit_shape != null:
		_hit_shape.transform = xform
	if _area_shape != null:
		_area_shape.transform = xform


func _surface_basis() -> Basis:
	var local_nrm := Basis.from_euler(rotation).inverse() * surface_normal
	var up := local_nrm.normalized() if local_nrm.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right := ref.cross(up).normalized()
	var back := right.cross(up).normalized()
	return Basis(right, up, back)
