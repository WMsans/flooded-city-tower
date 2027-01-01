class_name CryoTankToy
extends ToyProp
## Cryo tank: cools players against Heatwaves, shields floor from flares unless sky-exposed, and freezes sea-ice slabs.

const GROUP := &"cryo_toy"
const WEATHER_EVERY := 0.5 ## seconds between 2 Hz Heatwave flare shade checks
const CONTACT_EVERY := 0.25 ## seconds between 4 Hz player contact-chill checks
const CONTACT_RADIUS := 0.90 ## m contact chill reach
const CONTACT_FROST := 0.15 ## frozen added per contact tick
const CONTACT_COLD_RATE := 0.12 ## exposure.cold added per second on contact
const ICE_COOLDOWN := 3.0 ## seconds between water-drop SeaIce crusts
const FROST_RADIUS := 2.8
const SHATTER_RADIUS := 3.2
const SHATTER_SPEED := 10.0

@export var cooling_reach := 6.0
@export var flare_shade_immune := false
@export var shatter_on_blast := true
@export var shatter_on_impact := true
@export var sea_ice_on_submerge := true
@export var frost_burst_radius := FROST_RADIUS
@export var frost_burst_cooldown := 1.5
@export var vfx_scale := 1.0

var _ice_cd := 0.0
var _burst_cd := 0.0
var _cooling_paused := false
var _weather_clock := 0.0
var _contact_clock := 0.0

var _cryo_vfx := {}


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
	_sync_vfx_state()


func _sync_vfx_state() -> void:
	if not is_vfx_live() or vfx_root == null:
		return
	if _cryo_vfx.is_empty():
		_cryo_vfx = ElementalVfx.attach_cryo_ambient(vfx_root, {"origin": Vector3(0.0, 0.60, 0.0), "scale": vfx_scale})
	ElementalVfx.set_emitters(_cryo_vfx.emitters, is_active_cooling())


func _deplete() -> void:
	remove_from_group(GROUP)
	super._deplete()


func _on_shot(_mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var temp := float(st.get(&"temperature", st.get("temperature", 20.0)))
	var fire := float(st.get(&"fire_strength", st.get("fire_strength", 0.0)))
	if temp >= 200.0 or fire >= 0.3:
		if _burst_cd > 0.0:
			return
		frost_burst(frost_burst_radius)
		if has_unlimited_scoops():
			_burst_cd = frost_burst_cooldown
		else:
			scoops_left -= 1
			if scoops_left <= 0:
				_deplete()


func _on_nearby_blast(_center: Vector3, _radius: float, _dist: float) -> void:
	if shatter_on_blast:
		frost_burst(SHATTER_RADIUS)
		_deplete()
	elif _burst_cd <= 0.0:
		frost_burst(frost_burst_radius)
		_burst_cd = frost_burst_cooldown


func _on_impact_collision(speed: float) -> void:
	if shatter_on_impact and speed > SHATTER_SPEED:
		frost_burst(SHATTER_RADIUS)
		_deplete()


func _on_submerged(depth: float, _dt: float) -> void:
	if not sea_ice_on_submerge:
		return
	if depth <= 0.25 or _ice_cd > 0.0 or (not has_unlimited_scoops() and scoops_left <= 0):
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
	if not has_unlimited_scoops():
		scoops_left -= 1
		if scoops_left <= 0:
			_deplete()


func _tick_live(dt: float) -> void:
	_ice_cd = maxf(_ice_cd - dt, 0.0)
	_burst_cd = maxf(_burst_cd - dt, 0.0)
	if is_active_cooling() and not is_held():
		_contact_clock -= dt
		if _contact_clock <= 0.0:
			_contact_clock = CONTACT_EVERY
			for p in _contact_players(CONTACT_RADIUS):
				if p.chem != null:
					p.chem.add(&"frozen", CONTACT_FROST)
				if p.exposure != null:
					p.exposure.cold = minf(p.exposure.cold + CONTACT_COLD_RATE * CONTACT_EVERY, 1.0)
	_weather_clock -= dt
	if _weather_clock > 0.0:
		return
	_weather_clock = WEATHER_EVERY
	var paused := false
	if not flare_shade_immune:
		var w := _find_weather()
		if w != null and w.heat_flare_active() and _world_ready():
			paused = city.world.raycast(global_position + Vector3.UP * 0.5, Vector3.UP, Weather.ROOF_CHECK_RAY).is_empty()
	_cooling_paused = paused
	_sync_vfx_state()


func _siphon_payload() -> Dictionary:
	return {"material": Mat.SNOW, "state": {"frost": 1.0, "temperature": -40.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
