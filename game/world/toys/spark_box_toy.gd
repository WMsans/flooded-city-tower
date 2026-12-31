class_name SparkBoxToy
extends ToyProp
## Spark box: gives charged RUBBLE scoops and energizes nearby rubber pads, fuel drums, steel voxels, and flood water.

const GROUP := &"spark_box_toy"
const PROX_EVERY := 0.5 ## seconds between 2 Hz proximity/steel checks
const WATER_SHOCK_CD := 2.0 ## seconds between FloodHazards shock pulses while submerged
const RUBBER_REACH := 2.2 ## m to charge a nearby RubberBumperToy
const FUEL_REACH := 1.5 ## m to spark-ignite a nearby FuelDrumToy
const STEEL_MATS: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL]

var _prox_clock := 0.0
var _water_shock_cd := 0.0


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var wetness := float(st.get(&"wetness", st.get("wetness", 0.0)))
	if (mat == Mat.WATER or wetness >= 0.5) and _world_ready():
		city.world.add_element_sphere(global_position + Vector3.UP * 0.3, 2.2, {"charge": 1.0}, 0.8, 20.0)


func _on_submerged(depth: float, _dt: float) -> void:
	if depth > 0.25 and depth < 3.0 and _water_shock_cd <= 0.0:
		if is_instance_valid(city.hazards):
			city.hazards.add(global_position, Mat.RUBBLE, {&"charge": 1.0}, 2.5)
		_water_shock_cd = WATER_SHOCK_CD


func _tick_live(dt: float) -> void:
	_water_shock_cd = maxf(_water_shock_cd - dt, 0.0)
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"rubber_toy"):
			if node is RubberBumperToy:
				var pad := node as RubberBumperToy
				if not pad.depleted and not pad.proxy_mode and pad.global_position.distance_to(global_position) <= RUBBER_REACH:
					pad.charge(RubberBumperToy.CHARGE_LIFE)
		for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
			if node is FuelDrumToy:
				var drum := node as FuelDrumToy
				if not drum.depleted and not drum.proxy_mode and drum.global_position.distance_to(global_position) <= FUEL_REACH:
					drum.ignite(0.25)
	if not _world_ready():
		return
	var base := global_position + Vector3.UP * 0.35
	var probes: Array = [
		[base, Vector3.RIGHT, 0.9],
		[base, Vector3.LEFT, 0.9],
		[base, Vector3.BACK, 0.9],
		[base, Vector3.FORWARD, 0.9],
		[base, Vector3.DOWN, 0.7],
		[global_position + Vector3.UP * 0.6, Vector3.UP, 0.6],
	]
	for probe: Array in probes:
		var hit := city.world.raycast(probe[0] as Vector3, probe[1] as Vector3, float(probe[2]))
		if not hit.is_empty() and STEEL_MATS.has(int(hit.get("material", -1))):
			city.world.add_element_sphere(hit.position as Vector3, 1.1, {"charge": 1.0}, 0.8, 20.0)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.RUBBLE, "state": {"charge": 1.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
