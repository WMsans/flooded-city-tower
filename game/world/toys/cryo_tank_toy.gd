class_name CryoTankToy
extends ToyProp
## Cryo tank: cools players against Heatwaves, shields floor from flares unless sky-exposed, and freezes sea-ice slabs.

const GROUP := &"cryo_toy"
const WEATHER_EVERY := 0.5 ## seconds between 2 Hz Heatwave flare shade checks
const ICE_COOLDOWN := 3.0 ## seconds between water-drop SeaIce crusts
const FROST_RADIUS := 2.8
const SHATTER_RADIUS := 3.2
const SHATTER_SPEED := 10.0

var _ice_cd := 0.0
var _cooling_paused := false
var _weather_clock := 0.0

@onready var cold_mist: GPUParticles3D = get_node_or_null(^"Vfx/ColdMist") as GPUParticles3D


func is_active_cooling() -> bool:
	return not depleted and not proxy_mode and not _cooling_paused


func frost_burst(radius := FROST_RADIUS) -> void:
	if not _world_ready():
		return
	city.world.add_element_sphere(global_position + Vector3.UP * 0.4, radius,
		{"frost": 1.0, "temperature": -40.0}, 2.0, 20.0)


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or depleted:
		remove_from_group(GROUP)
	else:
		add_to_group(GROUP)
	if cold_mist != null:
		cold_mist.emitting = is_active_cooling()


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var temp := float(st.get(&"temperature", st.get("temperature", 20.0)))
	var fire := float(st.get(&"fire_strength", st.get("fire_strength", 0.0)))
	if temp >= 200.0 or fire >= 0.3:
		frost_burst(FROST_RADIUS)
		scoops_left -= 1
		if scoops_left <= 0:
			_deplete()


func _on_nearby_blast(_center: Vector3, _radius: float, _dist: float) -> void:
	frost_burst(SHATTER_RADIUS)
	_deplete()


func _on_impact_collision(speed: float) -> void:
	if speed > SHATTER_SPEED:
		frost_burst(SHATTER_RADIUS)
		_deplete()


func _on_submerged(depth: float, _dt: float) -> void:
	if depth <= 0.25 or _ice_cd > 0.0 or scoops_left <= 0:
		return
	if not is_instance_valid(city.sea_ice) or not is_instance_valid(city.flood):
		return
	var excl: Array[RID] = [get_rid()]
	var slab := city.sea_ice.crust(global_position, excl)
	if slab == null:
		return
	global_basis = Basis(Vector3.UP, global_rotation.y)
	angular_velocity = Vector3.ZERO
	global_position = Vector3(slab.global_position.x, city.flood.level + SeaIce.HALF_THICK + 0.12, slab.global_position.z)
	linear_velocity.y = maxf(linear_velocity.y, 0.0)
	_ice_cd = ICE_COOLDOWN
	scoops_left -= 1
	if scoops_left <= 0:
		_deplete()


func _tick_live(dt: float) -> void:
	_ice_cd = maxf(_ice_cd - dt, 0.0)
	_weather_clock -= dt
	if _weather_clock > 0.0:
		return
	_weather_clock = WEATHER_EVERY
	var w := _find_weather()
	var paused := false
	if w != null and w.heat_flare_active() and _world_ready():
		paused = city.world.raycast(global_position + Vector3.UP * 0.5, Vector3.UP, Weather.ROOF_CHECK_RAY).is_empty()
	_cooling_paused = paused
	if cold_mist != null:
		cold_mist.emitting = is_active_cooling()


func _siphon_payload() -> Dictionary:
	return {"material": Mat.SNOW, "state": {"frost": 1.0, "temperature": -40.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
