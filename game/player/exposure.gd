class_name Exposure
extends Node
## The Cold Snap and Heatwave exposure meters of one player: cold fills in the cold unless a fire is close, heat fills
## only after lingering on dry footing, and both eat directly into effective health, compounding with Injury.

const COLD_FILL := 35.0 ## seconds at full body strength in a lull
const COLD_SQUALL_FILL := 16.0 ## seconds exposed in a cold squall
const HEAT_FILL := 32.0 ## seconds on a dry perch after lingering
const HEAT_FLARE_FILL := 16.0 ## seconds in a heat flare
const FIRE_REACH := 6.0 ## metres within which fire clears cold
const LINGER := 3.0 ## seconds on the same dry spot before heat builds
const LINGER_MOVE := 2.0 ## metres from that spot still counted as the same
const FIRE_CHECK := 0.25 ## seconds between looks for nearby fire
const FIRE_DIRS := [
	Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(0, -1, 0),
	Vector3(0.57735027, 0.57735027, 0.57735027), Vector3(-0.57735027, 0.57735027, 0.57735027),
	Vector3(0.57735027, 0.57735027, -0.57735027), Vector3(-0.57735027, 0.57735027, -0.57735027),
	Vector3(0.57735027, -0.57735027, -0.57735027), Vector3(-0.57735027, -0.57735027, -0.57735027),
] ## 12 rays out from the player for the hot-voxel probe
const FIRE_RADII := [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5, 6.0] ## metres along each ray
const DRAIN_COLD := 3.0 ## seconds to clear cold near fire or out of the front
const DRAIN_HEAT := 4.0 ## seconds to clear heat on wet footing or after moving

var cold := 0.0 ## 0..1, full = hurting
var heat := 0.0 ## 0..1, full = hurting

var _weather: Weather
var _fire_clock := 0.0
var _by_fire := false
var _anchor := Vector3.ZERO
var _anchor_set := false
var _linger := 0.0


func _physics_process(dt: float) -> void:
	var p := get_parent() as Player
	if p == null or not p.active or p.state == Player.DEAD:
		return
	var w := _find_weather()
	if w == null or p.city == null:
		return
	var at := p.global_position
	var body := w.body_strength_at(at.y)

	if w.active() and w.tonight.has(&"cold"):
		_fire_clock -= dt
		if _fire_clock <= 0.0:
			_fire_clock = FIRE_CHECK
			_by_fire = _fire_near(at, p.city)
		if _by_fire:
			cold = move_toward(cold, 0.0, dt / DRAIN_COLD)
		else:
			var fill := COLD_SQUALL_FILL if w.squall() == &"squall" and not _sheltered() else COLD_FILL
			var wet := p.chem != null and p.chem.wet > 0.3
			cold = minf(cold + body / (fill * (0.5 if wet else 1.0)) * dt, 1.0)
	else:
		cold = move_toward(cold, 0.0, dt / DRAIN_COLD)
		_fire_clock = 0.0

	if w.active() and w.tonight.has(&"heat"):
		var dry := (p.chem == null or p.chem.wet <= 0.3) and _dry_footing(p)
		if dry:
			if not _anchor_set or _flat(at - _anchor) > LINGER_MOVE:
				_anchor = at
				_anchor_set = true
				_linger = 0.0
			_linger += dt
		else:
			_anchor_set = false
			_linger = 0.0
		if dry and _linger >= LINGER:
			var fill := HEAT_FLARE_FILL if w.squall() == &"squall" else HEAT_FILL
			heat = minf(heat + body / fill * dt, 1.0)
		else:
			heat = move_toward(heat, 0.0, dt / DRAIN_HEAT)
	else:
		heat = move_toward(heat, 0.0, dt / DRAIN_HEAT)
		_anchor_set = false
		_linger = 0.0

	if cold + heat > 0.0:
		p.check_vitality()


## Clears both exposure meters and their lingering state.
func clear() -> void:
	cold = 0.0
	heat = 0.0
	_fire_clock = 0.0
	_by_fire = false
	_anchor_set = false
	_linger = 0.0


## Whether something solid shields the player from the night's wind.
func _sheltered() -> bool:
	var p := get_parent() as Player
	var w := _find_weather()
	return p != null and p.city != null and w != null \
		and WindCone.sheltered(p.city, p.global_position + Vector3.UP * Player.CHEST, w.heading)


## The weather front of this run, found among the player's ancestors' children like SeaIce does.
func _find_weather() -> Weather:
	if is_instance_valid(_weather):
		return _weather
	var n := get_parent()
	while n != null:
		for child in n.get_children():
			if child is Weather:
				_weather = child
				return _weather
		n = n.get_parent()
	return null


## A voxel with temperature >= 250 C within FIRE_REACH on 12 rays plus the floor, or any burning cell in reach.
func _fire_near(at: Vector3, city: CityWorld) -> bool:
	var world := city.world
	for d: Vector3 in FIRE_DIRS:
		for r: float in FIRE_RADII:
			if _hot(world.get_chemistry(at + d * r)):
				return true
	if _hot(world.get_chemistry(at + Vector3.DOWN * 0.5)):
		return true
	var box := AABB(at - Vector3.ONE * FIRE_REACH, Vector3.ONE * (FIRE_REACH * 2.0))
	for p: Vector3 in world.get_burning_points(box, 32):
		if p.distance_to(at) <= FIRE_REACH:
			return true
	return false


static func _hot(chem: Dictionary) -> bool:
	return float(chem.get("temperature", 20.0)) >= 250.0 or bool(chem.get("burning", false))


## Whether the player stands on something dry and not Ice or Snow.
func _dry_footing(p: Player) -> bool:
	if p.state != Player.WALK and p.state != Player.CLIMB:
		return false
	var under := p.floor_contact()
	if under.is_empty():
		return false
	var s := Surface.read(p.city, under.get("collider"), -1, under.get("position", p.global_position))
	var mat := int(s.get("material", -1))
	if mat == Mat.ICE or mat == Mat.SNOW:
		return false
	return float(s.get("wetness", 0.0)) < 0.3


static func _flat(d: Vector3) -> float:
	return Vector2(d.x, d.z).length()
