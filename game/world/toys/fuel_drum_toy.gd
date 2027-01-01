class_name FuelDrumToy
extends ToyProp
## Buoyant fuel drum: gives oiled Mat.FUEL scoops and detonates after a short sizzle/spark fuse when ignited.

const GROUP := &"fuel_drum_toy"
const PROX_EVERY := 0.5 ## seconds between 2 Hz ground-fire checks
const BLAST_RADIUS := 4.5
const BLAST_HARDNESS := 4
const BLAST_HEAT := 700.0

var _fusing := false
var _fuse_left := 0.0
var _fuse_total := 0.6
var _prox_clock := 0.0
var _base_visual_scale := Vector3.ONE
var _pulse_mats: Array[StandardMaterial3D] = []

var _drum_vfx := {}


func _init() -> void:
	magnetic = true


func _ready() -> void:
	if visual_root != null:
		_base_visual_scale = visual_root.scale
	super._ready()


func is_fusing() -> bool:
	return _fusing


## Starts or shortens the detonation fuse.
func ignite(fuse_seconds: float) -> void:
	if proxy_mode or depleted:
		return
	if _fusing:
		_fuse_left = minf(_fuse_left, maxf(fuse_seconds, 0.0))
		return
	_fusing = true
	_fuse_left = maxf(fuse_seconds, 0.0)
	_fuse_total = maxf(fuse_seconds, 0.1)
	_sync_vfx_state()
	_collect_pulse_mats()


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if not is_vfx_live() or vfx_root == null:
		return
	if _drum_vfx.is_empty():
		_drum_vfx = ElementalVfx.attach_oil_drum_vfx(vfx_root)
	ElementalVfx.set_emitters(_drum_vfx.emitters, true)
	ElementalVfx.set_emitters(_drum_vfx.fuse_emitters, _fusing)
	(_drum_vfx.fuse_light as OmniLight3D).visible = _fusing


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	if frost > OIL_FROST_GEL:
		if _fusing:
			_defuse()
		return
	var charge := ToyProp.chem_field(st, &"charge", 0.0)
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	if charge >= 0.3:
		ignite(0.25)
	elif temp >= 200.0 or fire >= 0.3:
		ignite(0.6)


func _defuse() -> void:
	_fusing = false
	_fuse_left = 0.0
	_sync_vfx_state()
	if not _drum_vfx.is_empty():
		ElementalVfx.set_emitters_rate(_drum_vfx.fuse_emitters, 1.0)
	if visual_root != null:
		visual_root.scale = _base_visual_scale
	for mat in _pulse_mats:
		mat.emission_enabled = false


func _on_nearby_blast(_center: Vector3, _radius: float, _dist: float) -> void:
	ignite(0.15)


func _tick_live(dt: float) -> void:
	if _fusing:
		_fuse_left -= dt
		var progress := 1.0 - clampf(_fuse_left / _fuse_total, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(progress * TAU * (2.5 + 4.0 * progress))
		if visual_root != null:
			visual_root.scale = _base_visual_scale * (1.0 + (0.04 + 0.06 * progress) * pulse)
		for mat in _pulse_mats:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.52, 0.12)
			mat.emission_energy_multiplier = 0.6 + 2.2 * progress * (0.4 + 0.6 * pulse)
		if not _drum_vfx.is_empty():
			ElementalVfx.set_emitters_rate(_drum_vfx.fuse_emitters, 1.0 + progress)
			(_drum_vfx.fuse_light as OmniLight3D).light_energy = 1.2 + 2.4 * progress * (0.6 + 0.4 * pulse)
		if _fuse_left <= 0.0:
			_detonate()
		return
	if not _world_ready():
		return
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	var floor_chem := city.world.get_chemistry(global_position + Vector3.DOWN * 0.2)
	if float(floor_chem.get("frost", 0.0)) <= OIL_FROST_GEL and floor_chem.get("burning", false):
		ignite(0.8)


func _detonate() -> void:
	if depleted:
		return
	var pos := global_position
	var w := city.world if is_instance_valid(city) else null
	_deplete()
	if is_instance_valid(w):
		w.explode(pos, BLAST_RADIUS, BLAST_HARDNESS, BLAST_HEAT)


func _collect_pulse_mats() -> void:
	_pulse_mats.clear()
	if visual_root == null:
		return
	var stack: Array[Node] = [visual_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override is StandardMaterial3D:
				var dup := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				mi.material_override = dup
				_pulse_mats.append(dup)
			elif mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(i)
					if mat is StandardMaterial3D:
						var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						mi.set_surface_override_material(i, dup)
						_pulse_mats.append(dup)
		for child in node.get_children():
			stack.append(child)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.FUEL, "state": {"oil": 1.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
