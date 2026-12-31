class_name BlazingBrazier
extends ToyProp
## Low-poly charcoal brazier: stays lit to warm players, ignite fuel drums, and melt adjacent ice/snow/timber.
## Blizzard squalls snuff it while unsheltered; water shots erupt a steam geyser; fire/charge shots relight it.

const GROUP := &"brazier_toy"
const SQUALL_EXTINGUISH_S := 2.0 ## seconds unsheltered in a Blizzard squall before going out
const PROX_EVERY := 0.5 ## seconds between 2 Hz proximity/melt checks
const FUEL_IGNITE_REACH := 1.8 ## m to ignite a nearby FuelDrumToy
const HEAT_RADIUS := 0.85 ## m localized heat stamp onto adjacent meltable/flammable voxels
const MELT_MATS: Array[int] = [Mat.ICE, Mat.SNOW, Mat.TIMBER]

var lit := true
var _squall_grace := 0.0
var _prox_clock := 0.0
var _base_light_energy := 1.4

@onready var embers: GPUParticles3D = get_node_or_null(^"Vfx/Embers") as GPUParticles3D
@onready var flame_light: OmniLight3D = get_node_or_null(^"Vfx/FlameLight") as OmniLight3D


func _ready() -> void:
	if flame_light != null:
		_base_light_energy = flame_light.light_energy
	super._ready()


func is_lit() -> bool:
	return lit and not proxy_mode and not depleted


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
	_apply_lit_visuals()


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _apply_lit_visuals() -> void:
	var show := lit and not proxy_mode and not depleted
	var sputter := clampf(_squall_grace / SQUALL_EXTINGUISH_S, 0.0, 1.0)
	if embers != null:
		embers.emitting = show
		embers.speed_scale = lerpf(1.0, 0.45, sputter) if show and sputter > 0.0 else 1.0
	if flame_light != null:
		flame_light.visible = show
		if show:
			flame_light.light_energy = _base_light_energy * clampf(1.0 - sputter, 0.15, 1.0)


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var wetness := float(st.get(&"wetness", st.get("wetness", 0.0)))
	var frost := float(st.get(&"frost", st.get("frost", 0.0)))
	var temp := float(st.get(&"temperature", st.get("temperature", 20.0)))
	var fire := float(st.get(&"fire_strength", st.get("fire_strength", 0.0)))
	var charge := float(st.get(&"charge", st.get("charge", 0.0)))
	if mat == Mat.WATER or wetness >= 0.5:
		if lit:
			Geyser.erupt(city, global_position + Vector3.UP * 0.5, 1.0)
	elif frost >= 0.4 or temp <= 0.0:
		if lit:
			Geyser.erupt(city, global_position + Vector3.UP * 0.5, 0.35)
	elif temp >= 200.0 or fire >= 0.3 or charge >= 0.3:
		try_relight()


func _on_submerged(depth: float, _dt: float) -> void:
	if lit and depth > 0.35:
		Geyser.erupt(city, global_position, 1.0)
		lit = false
		_squall_grace = 0.0
		_apply_lit_visuals()


func _tick_live(dt: float) -> void:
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
	if not lit or not _world_ready():
		return
	_prox_clock -= dt
	if _prox_clock > 0.0:
		return
	_prox_clock = PROX_EVERY
	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
			if node is FuelDrumToy:
				var drum := node as FuelDrumToy
				if not drum.depleted and not drum.proxy_mode and drum.global_position.distance_to(global_position) <= FUEL_IGNITE_REACH:
					drum.ignite(0.8)
	var base := global_position + Vector3.UP * 0.35
	var probes: Array = [
		[base, Vector3.RIGHT, 0.9],
		[base, Vector3.LEFT, 0.9],
		[base, Vector3.BACK, 0.9],
		[base, Vector3.FORWARD, 0.9],
		[base, Vector3.DOWN, 0.7],
		[global_position + Vector3.UP * 0.6, Vector3.UP, 0.5],
	]
	for probe: Array in probes:
		var hit := city.world.raycast(probe[0] as Vector3, probe[1] as Vector3, float(probe[2]))
		if not hit.is_empty() and MELT_MATS.has(int(hit.get("material", -1))):
			city.world.add_element_sphere(hit.position as Vector3, HEAT_RADIUS,
				{"temperature": 700.0, "fire_strength": 0.8}, 0.6, 20.0)


func _in_unsheltered_blizzard_squall() -> bool:
	if not _world_ready():
		return false
	var w := _find_weather()
	if w == null or not w.active() or not w.tonight.has(&"cold") or w.squall() != &"squall":
		return false
	return not WindCone.sheltered(city, global_position + Vector3.UP * 0.5, w.heading)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.CHAR, "state": {"temperature": 700.0, "fire_strength": 0.95}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
