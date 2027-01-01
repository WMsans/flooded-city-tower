class_name Exposure
extends Node
## The Blizzard and Heatwave exposure meters of one player: both run at flat weather intensity (no altitude scaling),
## react directly to footing materials, shade, wetness, and nearby live heat/cold, and eat into effective health.

const COLD_LULL_FILL := 20.0 ## seconds at full intensity in a lull without heat
const COLD_SQUALL_MULT := 2.0 ## exposed Blizzard squall chill multiplier (1.0x behind windbreak)
const COLD_WET_MULT := 2.0 ## wet body chill multiplier
const COLD_CONDUCTIVE_MULT := 1.5 ## bare Steel / Rusted Steel / Ice / Snow / Permafrost footing
const COLD_INSULATE_MULT := 0.65 ## Foam / Rubber / Timber footing
const COLD_MAX_RATE := 1.0 / 5.0 ## cap stacked penalties so minimum freeze time is 5 s
const COLD_CONDUCTIVE_MATS: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL, Mat.ICE, Mat.SNOW, Mat.PERMAFROST]
const COLD_FOOTING: Array[int] = [Mat.ICE, Mat.SNOW, Mat.PERMAFROST] ## footing that soothes burns
const COLD_INSULATE_MATS: Array[int] = [Mat.FOAM, Mat.RUBBER, Mat.TIMBER]

const HEAT_OPEN_LULL_FILL := 20.0 ## seconds under open sky in a Heatwave lull
const HEAT_OPEN_FLARE_FILL := 11.0 ## seconds under open sky in a Heatwave flare
const HEAT_SHADE_FLARE_FILL := 28.0 ## seconds under cool shade during a Heatwave flare
const HEAT_OVEN_FILL := 12.0 ## seconds on superheated ground (>= HEAT_OVEN_TEMP), even under shade
const HEAT_OVEN_TEMP := 65.0 ## C floor temperature above which shade no longer protects
const HEAT_ROOF_RAY := 20.0 ## metres straight up checked for overhead shade
const HEAT_RETAIN_MULT := 1.35 ## exposed heat-retaining masonry/metal footing
const HEAT_FOAM_MULT := 0.7 ## insulating Foam footing
const HEAT_RETAIN_MATS: Array[int] = [
	Mat.STEEL, Mat.RUSTED_STEEL, Mat.CONCRETE, Mat.BRICK,
	Mat.ROCK, Mat.CLIFF_ROCK, Mat.MOSS_STONE, Mat.WEATHERED_STONE,
]

const FIRE_REACH := 6.0 ## metres within which live fire clears cold
const COLD_REACH := 6.0 ## metres within which live cold / Cryo-Vault clears heat
const PROBE_CHECK := 0.25 ## seconds between looks for nearby fire or cold
const PROBE_DIRS := [
	Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(0, -1, 0),
	Vector3(0.57735027, 0.57735027, 0.57735027), Vector3(-0.57735027, 0.57735027, 0.57735027),
	Vector3(0.57735027, 0.57735027, -0.57735027), Vector3(-0.57735027, 0.57735027, -0.57735027),
	Vector3(0.57735027, -0.57735027, -0.57735027), Vector3(-0.57735027, -0.57735027, -0.57735027),
] ## 12 rays out from the player for the voxel chemistry probe
const PROBE_RADII := [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5, 6.0] ## metres along each ray
const DRAIN_COLD := 3.0 ## seconds to clear cold near fire or out of the front
const DRAIN_HEAT := 3.5 ## seconds to clear heat when cooled or out of the front
const DRAIN_SHADE := 8.0 ## seconds to slowly clear heat in cool shade during a lull

var cold := 0.0 ## 0..1, full = lethal
var heat := 0.0 ## 0..1, full = lethal

var _weather: Weather
var _fire_clock := 0.0
var _by_fire := false
var _cold_clock := 0.0
var _by_cold := false
var _hazard_cold_hold := 0.0
var _hazard_heat_hold := 0.0
var _probes := {} ## remedy probe -> [physics frame it is good until, answer]


func _physics_process(dt: float) -> void:
	var p := get_parent() as Player
	if p == null or not p.active or p.state == Player.DEAD:
		return
	var w := _find_weather()
	if w == null or p.city == null:
		return
	var at := p.global_position
	var power := w.intensity()
	var foot := _footing(p)
	var mat := int(foot.get("material", -1))

	_hazard_cold_hold = maxf(_hazard_cold_hold - dt, 0.0)
	_hazard_heat_hold = maxf(_hazard_heat_hold - dt, 0.0)

	if w.active() and w.tonight.has(&"cold"):
		_fire_clock -= dt
		if _fire_clock <= 0.0:
			_fire_clock = PROBE_CHECK
			_by_fire = _fire_near(at, p.city)
		if _by_fire:
			cold = move_toward(cold, 0.0, dt / DRAIN_COLD)
		else:
			var rate := power / COLD_LULL_FILL
			if w.squall() == &"squall" and not _sheltered():
				rate *= COLD_SQUALL_MULT
			if p.chem != null and p.chem.wet > 0.3:
				rate *= COLD_WET_MULT
			if COLD_CONDUCTIVE_MATS.has(mat):
				rate *= COLD_CONDUCTIVE_MULT
			elif COLD_INSULATE_MATS.has(mat):
				rate *= COLD_INSULATE_MULT
			cold = minf(cold + minf(rate, COLD_MAX_RATE) * dt, 1.0)
	else:
		if _hazard_cold_hold <= 0.0:
			cold = move_toward(cold, 0.0, dt / DRAIN_COLD)
		_fire_clock = 0.0
		_by_fire = false

	if w.active() and w.tonight.has(&"heat"):
		_cold_clock -= dt
		if _cold_clock <= 0.0:
			_cold_clock = PROBE_CHECK
			_by_cold = _cold_near(at, p.city)
		var cooled := (p.chem != null and p.chem.wet > 0.3) or _by_cold \
			or mat == Mat.ICE or mat == Mat.SNOW or float(foot.get("wetness", 0.0)) >= 0.3
		if cooled:
			heat = move_toward(heat, 0.0, dt / DRAIN_HEAT)
		else:
			var roofed := not p.city.world.raycast(at + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, HEAT_ROOF_RAY).is_empty()
			var floor_temp := float(foot.get("temperature", 20.0))
			var flare := w.squall() == &"squall"
			if floor_temp >= HEAT_OVEN_TEMP:
				heat = minf(heat + (power / HEAT_OVEN_FILL) * dt, 1.0)
			elif roofed:
				if flare:
					heat = minf(heat + (power / HEAT_SHADE_FLARE_FILL) * dt, 1.0)
				else:
					heat = move_toward(heat, 0.0, dt / DRAIN_SHADE)
			else:
				var base := HEAT_OPEN_FLARE_FILL if flare else HEAT_OPEN_LULL_FILL
				var mat_mult := HEAT_RETAIN_MULT if HEAT_RETAIN_MATS.has(mat) else (HEAT_FOAM_MULT if mat == Mat.FOAM else 1.0)
				heat = minf(heat + (power / base) * mat_mult * dt, 1.0)
	else:
		if _hazard_heat_hold <= 0.0:
			heat = move_toward(heat, 0.0, dt / DRAIN_HEAT)
		_cold_clock = 0.0
		_by_cold = false

	if cold + heat > 0.0:
		p.check_vitality()


## Prevents clear-weather decay of cold while inside a freezing hazard zone.
func hold_cold(duration := 0.4) -> void:
	_hazard_cold_hold = maxf(_hazard_cold_hold, duration)


## Prevents clear-weather decay of heat while inside a radiant heat hazard zone.
func hold_heat(duration := 0.4) -> void:
	_hazard_heat_hold = maxf(_hazard_heat_hold, duration)


## Whether live fire is near enough to thaw frost wounds.
func near_fire() -> bool:
	return _probed(&"fire", func(p: Player) -> bool: return _fire_near(p.global_position, p.city))


## Whether live cold is near enough to soothe burns: frost on the body, ice underfoot (floes too, which the voxel
## probe cannot see), or anything cold in reach.
func near_cold() -> bool:
	return _probed(&"cold", func(p: Player) -> bool:
		if p.chem != null and p.chem.frozen > ChemBody.WRITE:
			return true
		var foot := _footing(p)
		return int(foot.get("material", -1)) in COLD_FOOTING or _chilled(foot) or _cold_near(p.global_position, p.city))


## Whether the player stands on or grips rubber.
func on_rubber() -> bool:
	return _probed(&"rubber", func(p: Player) -> bool: return int(_footing(p).get("material", -1)) == Mat.RUBBER)


## The answer of `look`, looked up again only every PROBE_CHECK seconds.
func _probed(key: StringName, look: Callable) -> bool:
	var p := get_parent() as Player
	if p == null or p.city == null:
		return false
	var now := Engine.get_physics_frames()
	var last: Array = _probes.get(key, [-1, false])
	if now >= int(last[0]):
		last = [now + int(PROBE_CHECK * Engine.physics_ticks_per_second), bool(look.call(p))]
		_probes[key] = last
	return last[1]


## Clears both exposure meters and cached probe states.
func clear() -> void:
	cold = 0.0
	heat = 0.0
	_fire_clock = 0.0
	_by_fire = false
	_cold_clock = 0.0
	_by_cold = false
	_hazard_cold_hold = 0.0
	_hazard_heat_hold = 0.0
	_probes.clear()


## Whether something solid shields the player from the night's wind.
func _sheltered() -> bool:
	var p := get_parent() as Player
	var w := _find_weather()
	return p != null and p.city != null and w != null \
		and WindCone.sheltered(p.city, p.global_position + Vector3.UP * Player.CHEST, w.heading)


## The weather front of this run, found among the player's ancestors' children.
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


## Surface state under the player's feet or wall grip; {} when airborne or swimming.
func _footing(p: Player) -> Dictionary:
	if p.state != Player.WALK and p.state != Player.CLIMB:
		return {}
	var under := p.floor_contact()
	if under.is_empty():
		return {}
	return Surface.read(p.city, under.get("collider"), -1, under.get("position", p.global_position))


## A voxel with temperature >= 250 C within FIRE_REACH on 12 rays plus the floor, or any burning cell in reach.
func _fire_near(at: Vector3, city: CityWorld) -> bool:
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"brazier_toy"):
			if node is BlazingBrazier:
				var b := node as BlazingBrazier
				if b.is_lit() and b.global_position.distance_to(at) <= maxf(FIRE_REACH, b.warm_reach):
					return true
	var world := city.world
	for d: Vector3 in PROBE_DIRS:
		for r: float in PROBE_RADII:
			if _hot(world.get_chemistry(at + d * r)):
				return true
	if _hot(world.get_chemistry(at + Vector3.DOWN * 0.5)):
		return true
	var box := AABB(at - Vector3.ONE * FIRE_REACH, Vector3.ONE * (FIRE_REACH * 2.0))
	for p: Vector3 in world.get_burning_points(box, 32):
		if p.distance_to(at) <= FIRE_REACH:
			return true
	return false


## A live Cryo toy or cold/frosted voxel (temperature <= 0 C or frost >= 0.4) within COLD_REACH.
func _cold_near(at: Vector3, city: CityWorld) -> bool:
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"cryo_toy"):
			if node is CryoTankToy:
				var c := node as CryoTankToy
				if c.is_active_cooling() and c.global_position.distance_to(at) <= maxf(COLD_REACH, c.cooling_reach):
					return true
	var world := city.world
	if _chilled(world.get_chemistry(at + Vector3.DOWN * 0.5)):
		return true
	for d: Vector3 in PROBE_DIRS:
		for r: float in PROBE_RADII:
			if _chilled(world.get_chemistry(at + d * r)):
				return true
	return false


static func _hot(chem: Dictionary) -> bool:
	return float(chem.get("temperature", 20.0)) >= 250.0 or bool(chem.get("burning", false))


static func _chilled(chem: Dictionary) -> bool:
	return float(chem.get("temperature", 20.0)) <= 0.0 or float(chem.get("frost", 0.0)) >= 0.4
