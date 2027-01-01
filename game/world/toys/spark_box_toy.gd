class_name SparkBoxToy
extends ToyProp
## Spark box: gives charged RUBBLE scoops and energizes nearby rubber pads, fuel drums, steel voxels, and flood water.

const GROUP := &"spark_box_toy"
const PROX_EVERY := 0.5 ## seconds between 2 Hz proximity/steel checks
const CONTACT_EVERY := 0.25 ## seconds between 4 Hz player contact-shock checks
const CONTACT_RADIUS := 0.85 ## m contact shock reach
const CONTACT_DAMAGE := 6.0 ## damage per contact shock
const CONTACT_PUSH := 5.0 ## m/s outward knockback on shock
const CONTACT_CHARGE := 0.7 ## charged added on shock
const SHOCK_COOLDOWN := 1.5 ## seconds per-player shock cooldown
const WATER_SHOCK_CD := 2.0 ## seconds between FloodHazards shock pulses while submerged
const RUBBER_REACH := 2.2 ## m to charge a nearby RubberBumperToy
const FUEL_REACH := 1.5 ## m to spark-ignite a nearby FuelDrumToy
const STEEL_MATS: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL]

@export var rubber_reach := RUBBER_REACH
@export var fuel_reach := FUEL_REACH
@export var terminal_origin_y := 0.45
@export var side_probe_len := 0.85
@export var top_probe_len := 0.6
@export var water_arc_radius := 2.2
@export var vfx_scale := 1.0
@export var vfx_lift := 0.14 ## m the arcs sit above terminal_origin_y

var _prox_clock := 0.0
var _contact_clock := 0.0
var _shock_cds := {} ## int player instance_id -> float seconds remaining
var _water_shock_cd := 0.0
var _oil_blast_cd := 0.0
var _elec_vfx := {}


func _init() -> void:
	magnetic = true


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	if not is_vfx_live() or vfx_root == null:
		return
	if _elec_vfx.is_empty():
		_elec_vfx = ElementalVfx.attach_electric_cluster(vfx_root, {"mode": ElectricArcRig.Mode.LOCAL_TERMINAL,
			"origin": Vector3(0.0, terminal_origin_y + vfx_lift, 0.0), "scale": vfx_scale,
			"spark_radius": 0.28 * vfx_scale, "spark_amount": 16, "add_light": true, "light_range": 3.5 * vfx_scale})
	_elec_vfx.arc_rig.active = true
	ElementalVfx.set_emitters(_elec_vfx.emitters, true)


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	if not _world_ready():
		return
	var oil := ToyProp.shot_oil(mat, st)
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	if oil >= OIL_IGNITION and frost <= OIL_FROST_GEL:
		if _oil_blast_cd <= 0.0:
			_oil_blast_cd = OIL_FUSE
			var thick := oil >= OIL_THICK
			var radius := OIL_BLAST_THICK if thick else OIL_BLAST_THIN
			var power := OIL_POWER_THICK if thick else OIL_POWER_THIN
			city.world.explode(global_position, radius, power, OIL_BLAST_HEAT)
		return
	var wetness := ToyProp.chem_field(st, &"wetness", 0.0)
	if mat == Mat.WATER or wetness >= 0.5:
		city.world.add_element_sphere(global_position + Vector3.UP * 0.3, water_arc_radius, {"charge": 1.0}, 0.8, 20.0)
		_energize_nearby_toys(water_arc_radius, water_arc_radius)


func _on_submerged(depth: float, _dt: float) -> void:
	if depth > 0.25 and depth < 3.0 and _water_shock_cd <= 0.0:
		if is_instance_valid(city.hazards):
			city.hazards.add(global_position, Mat.WATER, {&"charge": 1.0}, 2.5)
		_water_shock_cd = WATER_SHOCK_CD


func _tick_live(dt: float) -> void:
	_water_shock_cd = maxf(_water_shock_cd - dt, 0.0)
	_oil_blast_cd = maxf(_oil_blast_cd - dt, 0.0)
	if not _shock_cds.is_empty():
		var expired: Array = []
		for pid in _shock_cds:
			var left := float(_shock_cds[pid]) - dt
			if left <= 0.0:
				expired.append(pid)
			else:
				_shock_cds[pid] = left
		for pid in expired:
			_shock_cds.erase(pid)
	if not is_held():
		_contact_clock -= dt
		if _contact_clock <= 0.0:
			_contact_clock = CONTACT_EVERY
			for p in _contact_players(CONTACT_RADIUS):
				var pid := p.get_instance_id()
				if float(_shock_cds.get(pid, 0.0)) > 0.0:
					continue
				if _world_ready():
					var fc := p.floor_contact()
					if not fc.is_empty():
						var surf := Surface.read(city, fc.get("collider"), -1, fc.get("position", p.global_position))
						if int(surf.get("material", -1)) == Mat.RUBBER:
							continue
				_shock_cds[pid] = SHOCK_COOLDOWN
				p.hurt(CONTACT_DAMAGE, Wounds.SHOCK)
				var away := p.global_position - global_position
				away.y = 0.0
				var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.RIGHT
				p.velocity += dir * CONTACT_PUSH
				if p.chem != null:
					p.chem.add(&"charged", CONTACT_CHARGE)
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	_energize_nearby_toys(rubber_reach, fuel_reach)
	if not _world_ready():
		return
	var bx := global_basis.x.normalized()
	var by := global_basis.y.normalized()
	var bz := global_basis.z.normalized()
	var origin := global_position + by * terminal_origin_y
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
			var oiled := _oil_blast_cd <= 0.0 and _has_unfrozen_oil(hit_pos - hit_nrm * 0.25)
			if STEEL_MATS.has(hit_mat) or oiled:
				city.world.add_element_sphere(hit_pos, 1.1, {"charge": 1.0}, 0.8, 20.0)
	if _oil_blast_cd <= 0.0:
		var under := global_position + Vector3.DOWN * 0.25
		if _has_unfrozen_oil(under):
			city.world.add_element_sphere(under, 1.1, {"charge": 1.0}, 0.8, 20.0)


func _energize_nearby_toys(pad_reach: float, drum_reach: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"rubber_toy"):
		if node is RubberBumperToy:
			var pad := node as RubberBumperToy
			if not pad.depleted and not pad.proxy_mode and pad.global_position.distance_to(global_position) <= pad_reach:
				pad.charge(RubberBumperToy.CHARGE_LIFE)
	for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not node.has_method(&"ignite") or not (node is Node3D):
			continue
		if bool(node.get(&"depleted")) or bool(node.get(&"proxy_mode")):
			continue
		if (node as Node3D).global_position.distance_to(global_position) <= drum_reach:
			node.call(&"ignite", 0.25)


func _has_unfrozen_oil(pos: Vector3) -> bool:
	var chem := city.world.get_chemistry(pos)
	return float(chem.get("oil", 0.0)) >= OIL_IGNITION and float(chem.get("frost", 0.0)) <= OIL_FROST_GEL


func _siphon_payload() -> Dictionary:
	return {"material": Mat.RUBBLE, "state": {"charge": 1.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
