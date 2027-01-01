class_name OilSeepHazard
extends WorldHazard
## Dark glossy oil seep / tar basin. Unlimited Oil siphon source.
## Coats and slows players until frozen inert by frost; explodes violently on fire or charge while unfrozen.

const BASIN_RADIUS := 1.8 ## 3.6 m wide basin
const ROCKS := preload("res://game/world/models/rocks.glb")
const CONTACT_HEIGHT := 0.8
const TICK_EVERY := 0.25 ## 4 Hz live update
const SPEED_DAMP := 0.55
const BLAST_RADIUS := 4.5
const BLAST_HARDNESS := 4
const BLAST_HEAT := 800.0
const SCOOP_AMOUNT := 16

var frozen_inert := false

var _tick_clock := 0.0
var _slick_mesh: MeshInstance3D
var _slick_mat: ShaderMaterial
var _oil_vfx := {}


func _init() -> void:
	max_scoops = -1


func _build_visuals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	for i in 18:
		var ang := (float(i) / 18.0) * TAU
		var size := Vector3(rng.randf_range(0.36, 0.5), rng.randf_range(0.22, 0.38), rng.randf_range(0.6, 0.72))
		var rock := "Rock_%d" % (i % 5 + 1)
		var chunk := PropModel.make(ROCKS, size, Basis.IDENTITY, func(n: String) -> String: return n if n == rock else "")
		PropModel.paint(chunk, Color(0.24, 0.22, 0.20))
		chunk.position = Vector3(cos(ang) * BASIN_RADIUS, 0.0, sin(ang) * BASIN_RADIUS)
		chunk.rotation.y = -ang
		visual_root.add_child(chunk)

	_slick_mesh = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = BASIN_RADIUS - 0.05
	disc.bottom_radius = BASIN_RADIUS
	disc.height = 0.16
	disc.radial_segments = 16
	_slick_mesh.mesh = disc
	_slick_mat = ElementalVfx.make_surface_material(1)
	_slick_mesh.material_override = _slick_mat
	_slick_mesh.position = Vector3(0.0, 0.08, 0.0)
	visual_root.add_child(_slick_mesh)

	# Colliders for HitBody (Layer 6) and SiphonArea (Layer 5)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = BASIN_RADIUS
	cyl.height = 0.35
	col.shape = cyl
	col.position = Vector3(0.0, 0.175, 0.0)
	hit_body.add_child(col)

	if siphon_area != null:
		var s_col := CollisionShape3D.new()
		var s_cyl := CylinderShape3D.new()
		s_cyl.radius = BASIN_RADIUS
		s_cyl.height = 0.55
		s_col.shape = s_cyl
		s_col.position = Vector3(0.0, 0.275, 0.0)
		siphon_area.add_child(s_col)


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or cleared_flag:
		return
	if _oil_vfx.is_empty():
		_oil_vfx = ElementalVfx.attach_oil_seep_vfx(vfx_root, {"radius": BASIN_RADIUS - 0.15})
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if _oil_vfx.is_empty():
		return
	var live := not proxy_mode and not cleared_flag
	ElementalVfx.set_emitters(_oil_vfx.emitters, live and not frozen_inert)
	ElementalVfx.set_emitters(_oil_vfx.rime_emitters, live and frozen_inert)


func _tick_live(dt: float) -> void:
	if frozen_inert:
		return
	_tick_clock -= dt
	if _tick_clock > 0.0:
		return
	_tick_clock = TICK_EVERY

	for p in _players_within(BASIN_RADIUS + 0.5):
		var delta := p.global_position - global_position
		if Vector2(delta.x, delta.z).length() < BASIN_RADIUS and absf(delta.y) < CONTACT_HEIGHT:
			if p.chem != null:
				p.chem.add(&"oiled", 1.0)
			if p.is_on_floor():
				p.velocity.x *= SPEED_DAMP
				p.velocity.z *= SPEED_DAMP


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	if frost > 0.3:
		_freeze_inert()
		return
	if frozen_inert:
		return
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	var charge := ToyProp.chem_field(st, &"charge", 0.0)
	if temp >= 200.0 or fire >= 0.3 or charge >= 0.3:
		if is_instance_valid(city.world):
			city.world.explode(global_position, BLAST_RADIUS, BLAST_HARDNESS, BLAST_HEAT)
		mark_cleared()


func _freeze_inert() -> void:
	if frozen_inert:
		return
	frozen_inert = true
	if _slick_mat != null:
		_slick_mat.set_shader_parameter(&"freeze_mix", 1.0)
	_sync_vfx_state()


func _siphon_payload() -> Dictionary:
	return {
		"material": Mat.FUEL,
		"state": {"oil": 1.0},
		"amount": SCOOP_AMOUNT,
	}
