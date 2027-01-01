class_name BlazingBrazier
extends ToyProp
## Low-poly charcoal brazier: stays lit to warm players, ignite fuel drums, and melt adjacent ice/snow/timber.
## Blizzard squalls snuff it while unsheltered; water shots erupt a steam geyser; fire/charge shots relight it.

const GROUP := &"brazier_toy"
const SQUALL_EXTINGUISH_S := 2.0 ## seconds unsheltered in a Blizzard squall before going out
const PROX_EVERY := 0.5 ## seconds between 2 Hz proximity/melt checks
const CONTACT_EVERY := 0.25 ## seconds between 4 Hz player contact-burn checks
const CONTACT_RADIUS := 0.90 ## m horizontal contact burn reach (covers brazier/campfire radius + player capsule)
const CONTACT_TOP := 1.25 ## m above origin covered by the open flame / rim
const CONTACT_DPS := 10.0 ## damage per second on contact
const CONTACT_BURN := 0.35 ## burning added per contact tick
const FUEL_IGNITE_REACH := 1.8 ## m to ignite a nearby FuelDrumToy
const HEAT_RADIUS := 0.85 ## m localized heat stamp onto adjacent meltable/flammable voxels
const MELT_MATS: Array[int] = [Mat.ICE, Mat.SNOW, Mat.TIMBER]

@export var windproof := false
@export var warm_reach := 6.0
@export var fuel_ignite_reach := FUEL_IGNITE_REACH
@export var geyser_scale := 1.0
@export var heat_origin_y := 0.55
@export var side_probe_len := 0.85
@export var top_probe_len := 0.55
@export var heat_radius := HEAT_RADIUS
@export var submerge_extinguish_depth := 0.35
@export var vfx_scale := 1.0
@export var soot_scale := 1.0

var lit := true:
	set(v):
		lit = v
		if is_inside_tree():
			_apply_lit_visuals()
var _squall_grace := 0.0
var _prox_clock := 0.0
var _contact_clock := 0.0
var _base_light_energy := 1.4
var _oil_fuse_left := 0.0
var _oil_fuse_level := 0.0
var _oil_coat := 0.0
var _fire_vfx := {}
var _flicker_clock := 0.0

@onready var lit_model: Node3D = get_node_or_null(^"Visual/LitModel") as Node3D
@onready var unlit_model: Node3D = get_node_or_null(^"Visual/UnlitModel") as Node3D
@onready var flame_light: OmniLight3D = get_node_or_null(^"Vfx/FlameLight") as OmniLight3D


func _init() -> void:
	magnetic = true


func _ready() -> void:
	if flame_light != null:
		_base_light_energy = flame_light.light_energy
	super._ready()


func is_lit() -> bool:
	return lit and not proxy_mode and not depleted


func is_oil_fusing() -> bool:
	return _oil_fuse_left > 0.0 and not proxy_mode and not depleted


func can_siphon() -> bool:
	return lit and super.can_siphon()


## Relights the brazier unless blocked by an unsheltered Blizzard squall.
func try_relight() -> bool:
	if proxy_mode or depleted or _in_unsheltered_blizzard_squall():
		return false
	lit = true
	_squall_grace = 0.0
	_apply_lit_visuals()
	return true


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	if is_vfx_live() and _fire_vfx.is_empty() and vfx_root != null:
		_fire_vfx = ElementalVfx.attach_fire_cluster(vfx_root, {"origin": Vector3(0.0, heat_origin_y, 0.0),
			"radius": 0.30 * vfx_scale, "scale": vfx_scale, "soot_scale": soot_scale})
	_apply_lit_visuals()


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _apply_lit_visuals() -> void:
	if lit_model != null:
		lit_model.visible = lit
	if unlit_model != null:
		unlit_model.visible = not lit
	var show := lit and is_vfx_live()
	var sputter := clampf(_squall_grace / SQUALL_EXTINGUISH_S, 0.0, 1.0)
	if not _fire_vfx.is_empty():
		var weak := sputter if show else 0.0
		ElementalVfx.set_emitters(_fire_vfx.emitters, show)
		ElementalVfx.set_emitters_rate(_fire_vfx.emitters, lerpf(1.0, 0.45, weak), lerpf(1.0, 0.35, weak))
	if flame_light != null:
		flame_light.visible = show
		if show:
			flame_light.light_energy = _base_light_energy * clampf(1.0 - sputter, 0.15, 1.0)


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var oil := ToyProp.shot_oil(mat, st)
	var wetness := ToyProp.chem_field(st, &"wetness", 0.0)
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	var fire := ToyProp.chem_field(st, &"fire_strength", 0.0)
	var charge := ToyProp.chem_field(st, &"charge", 0.0)
	if frost > OIL_FROST_GEL and (_oil_fuse_left > 0.0 or _oil_coat > 0.0):
		_oil_fuse_left = 0.0
		_oil_fuse_level = 0.0
		_oil_coat = 0.0
		_apply_lit_visuals()
	if oil >= OIL_IGNITION and frost <= OIL_FROST_GEL:
		if lit:
			_ignite_oil(oil)
		else:
			_oil_coat = maxf(_oil_coat, oil)
		return
	if charge >= 0.3 and _oil_fuse_left > 0.0:
		_detonate_oil()
		return
	if mat == Mat.WATER or wetness >= 0.5:
		if lit:
			Geyser.erupt(city, global_position + Vector3.UP * 0.5, geyser_scale)
	elif frost >= 0.4 or temp <= 0.0:
		if lit:
			Geyser.erupt(city, global_position + Vector3.UP * 0.5, 0.35 * geyser_scale)
	elif temp >= 200.0 or fire >= 0.3 or charge >= 0.3:
		if try_relight() and _oil_coat >= OIL_IGNITION:
			var coat := _oil_coat
			_oil_coat = 0.0
			if charge >= 0.3:
				_oil_fuse_level = maxf(_oil_fuse_level, coat)
				_detonate_oil()
			else:
				_ignite_oil(coat)


func _on_submerged(depth: float, _dt: float) -> void:
	if lit and depth > submerge_extinguish_depth:
		if is_instance_valid(city.hazards):
			city.hazards.ignite(global_position)
		Geyser.erupt(city, global_position, geyser_scale)
		lit = false
		_squall_grace = 0.0
		_oil_fuse_left = 0.0
		_oil_fuse_level = 0.0
		_oil_coat = 0.0
		_apply_lit_visuals()


func _tick_live(dt: float) -> void:
	if _oil_coat > 0.0:
		_oil_coat = maxf(_oil_coat - 0.003 * dt, 0.0)
	if _oil_fuse_left > 0.0:
		_oil_fuse_left -= dt
		var flare := 1.0 - clampf(_oil_fuse_left / OIL_FUSE, 0.0, 1.0)
		if flame_light != null:
			flame_light.visible = true
			flame_light.light_energy = _base_light_energy * (1.8 + 2.2 * flare)
		if not _fire_vfx.is_empty():
			ElementalVfx.set_emitters(_fire_vfx.emitters, true)
			ElementalVfx.set_emitters_rate(_fire_vfx.emitters, 2.0 + 1.5 * flare)
		if _oil_fuse_left <= 0.0:
			_detonate_oil()
	if lit:
		if _in_unsheltered_blizzard_squall():
			_squall_grace += dt
			if _squall_grace >= SQUALL_EXTINGUISH_S:
				lit = false
				_squall_grace = 0.0
			_apply_lit_visuals()
		elif _squall_grace > 0.0:
			_squall_grace = maxf(_squall_grace - dt * 2.0, 0.0)
			_apply_lit_visuals()
	if is_lit() and _oil_fuse_left <= 0.0 and _squall_grace <= 0.0 and flame_light != null:
		_flicker_clock += dt
		flame_light.light_energy = _base_light_energy * (0.92 + 0.08 * sin(_flicker_clock * 11.0)
			* sin(_flicker_clock * 4.7))
	if is_lit() and not is_held():
		_contact_clock -= dt
		if _contact_clock <= 0.0:
			_contact_clock = CONTACT_EVERY
			for p in _contact_players(sqrt(CONTACT_RADIUS * CONTACT_RADIUS + CONTACT_TOP * CONTACT_TOP)):
				var delta := p.global_position - global_position
				var dist_xz := Vector2(delta.x, delta.z).length()
				if dist_xz <= CONTACT_RADIUS and delta.y >= -0.15 and delta.y <= CONTACT_TOP:
					p.hurt(CONTACT_DPS * CONTACT_EVERY, Wounds.BURN)
					if p.chem != null:
						p.chem.add(&"burning", CONTACT_BURN)
	if not lit or not _world_ready():
		return
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
			if not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if not node.has_method(&"ignite") or not (node is Node3D):
				continue
			if bool(node.get(&"depleted")) or bool(node.get(&"proxy_mode")):
				continue
			if (node as Node3D).global_position.distance_to(global_position) <= fuel_ignite_reach:
				node.call(&"ignite", 0.8)
	var bx := global_basis.x.normalized()
	var by := global_basis.y.normalized()
	var bz := global_basis.z.normalized()
	var origin := global_position + by * heat_origin_y
	var probes: Array = [
		[origin, bx, side_probe_len],
		[origin, -bx, side_probe_len],
		[origin, bz, side_probe_len],
		[origin, -bz, side_probe_len],
		[origin, by, top_probe_len],
	]
	for probe: Array in probes:
		var hit := city.world.raycast(probe[0] as Vector3, probe[1] as Vector3, float(probe[2]))
		if not hit.is_empty():
			var hit_pos: Vector3 = hit.position
			var hit_mat := int(hit.get("material", -1))
			var hit_nrm: Vector3 = hit.get("normal", Vector3.UP)
			var oiled := _oil_fuse_left <= 0.0 and _has_unfrozen_oil(hit_pos - hit_nrm * 0.25)
			if MELT_MATS.has(hit_mat) or oiled:
				city.world.add_element_sphere(hit_pos, heat_radius,
					{"temperature": 700.0, "fire_strength": 0.8}, 0.6, 20.0)
	if _oil_fuse_left <= 0.0:
		var under := global_position + Vector3.DOWN * 0.25
		if _has_unfrozen_oil(under):
			city.world.add_element_sphere(under, heat_radius,
				{"temperature": 700.0, "fire_strength": 0.8}, 0.6, 20.0)


func _ignite_oil(oil: float) -> void:
	_oil_fuse_level = maxf(_oil_fuse_level, oil)
	if _oil_fuse_left <= 0.0:
		_oil_fuse_left = OIL_FUSE


func _detonate_oil() -> void:
	var level := _oil_fuse_level
	_oil_fuse_left = 0.0
	_oil_fuse_level = 0.0
	_oil_coat = 0.0
	_apply_lit_visuals()
	if proxy_mode or depleted or not _world_ready():
		return
	var thick := level >= OIL_THICK
	var radius := OIL_BLAST_THICK if thick else OIL_BLAST_THIN
	var power := OIL_POWER_THICK if thick else OIL_POWER_THIN
	city.world.explode(global_position, radius, power, OIL_BLAST_HEAT)


func _has_unfrozen_oil(pos: Vector3) -> bool:
	var chem := city.world.get_chemistry(pos)
	return float(chem.get("oil", 0.0)) >= OIL_IGNITION and float(chem.get("frost", 0.0)) <= OIL_FROST_GEL


func _in_unsheltered_blizzard_squall() -> bool:
	if windproof or not _world_ready():
		return false
	var w := _find_weather()
	if w == null or not w.active() or not w.tonight.has(&"cold") or w.squall() != &"squall":
		return false
	return not WindCone.sheltered(city, global_position + Vector3.UP * 0.5, w.heading)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.CHAR, "state": {"temperature": 700.0, "fire_strength": 0.95}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
