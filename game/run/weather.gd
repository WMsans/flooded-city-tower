class_name Weather
extends Node
## The night's weather fronts, seeded by the run. Each shows on the horizon from midday, blows from dusk to dawn, and
## is stronger the higher above the flood. It works on the world round every player.

signal strike_warned(at: Vector3) ## a bolt has picked its spot and will land after STRIKE_TELEGRAPH seconds

const SHELTER: Array[StringName] = [&"cold", &"debris", &"wind"] ## primaries answered by fortifying
const RELOCATE: Array[StringName] = [&"surge", &"thunder", &"heat"] ## primaries answered by moving
const MODIFIERS: Array[StringName] = [&"rain", &"fog"]
const FRONTS: Array[StringName] = [&"cold", &"debris", &"wind", &"surge", &"thunder", &"heat", &"rain", &"fog"]
const CLASHES: Array = [[&"cold", &"heat"], [&"thunder", &"heat"], [&"thunder", &"rain"], [&"heat", &"rain"], [&"rain", &"fog"]] ## never both in one night
const ALTITUDE_FULL := 80.0 ## metres above the flood where a front is at full strength
const TELEGRAPH := 2.0 ## seconds of warning at the end of each lull
const LULL_MIN := 10.0
const LULL_MAX := 15.0
const SQUALL_MIN := 15.0
const SQUALL_MAX := 20.0
const LULL_GUST := 0.3 ## of full gust in a lull or telegraph
const TICK := 1.0 ## seconds in which the whole box round a player is worked over once
const BOX := 40.0 ## metres a side of that box
const STEP := 2.0 ## metres between the places rain and heat look down at
const SIDE := int(BOX / STEP)
const RAIN_RATE := 2.0 ## per second on each patch, for LIFE: about 0.2 of the way to soaked a tick at full strength
const DRY_RATE := 8.0
const LIFE := 0.1 ## seconds a patch of rain, heat or cold lasts: one chemistry tick
const STRIKE_TELEGRAPH := 2.0 ## seconds a blue crackle marks the target before the bolt lands
const STRIKE_EVERY := 12.0
const STRIKE_SQUALL := 8.0 ## seconds between strikes during a squall
const BOLT := 55.0 ## HP for a direct hit at full body strength
const PULSE := 20.0 ## HP for a shock wavefront along wet or steel floor at full body strength
const CRATER := 2.0 ## metres of roof blasted away by a strike
const STRIKE_REACH := 30.0 ## metres from a player lightning looks
const STRIKE_STEP := 1.0
const BOLT_REACH := 1.5 ## metres from the strike a player takes the direct bolt
const PULSE_REACH := 8.0 ## metres from the strike a wet or steel floor carries the shock
const WET_CONDUCT := 0.3 ## wetness at which a surface conducts enough to draw lightning
const BODY_HEIGHT := 1.8 ## player capsule height, for distance to the bolt
const COLD := -15.0 ## what cold pulls the wet the sky sees toward
const HEAT := 45.0 ## what heat pulls everything the sky sees toward
const COLD_RATE := 12.0 ## per second on each patch, like RAIN_RATE: enough to freeze the wet, slowly, at the waterline
const HEAT_RATE := 4.0 ## less, and a waterline pull is under the half degree the chemistry drops as rest
const DAMP := 0.3 ## wetter than this, or already frosted, cold works on it
const DEEP := 0.75 ## metres: the middle of the layer heat and cold work on, from just over the surface to 1.5 m in
const QUARTERS: Array[Vector3] = [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5)] ## of STEP
const FOG := 0.05 ## fog density added at full strength
const FOG_SIGHT := 25.0 ## metres seen through it at full strength
const GUST := 900.0 ## N on each square metre of a body's face at full strength (WindCone.strength)
const SURGE := 1.5 ## times the night's rise
const SURGE_STEAM := 18.0 ## HP/s base under a low roof in a Surge squall
const SURGE_BAND := 12.0 ## metres above the flood the steam reaches
const SURGE_ROOF := 6.0 ## metres straight up to solid terrain for steam to gather

static var _spots: PackedVector2Array ## every place round a player lightning looks down at

var city: CityWorld
var clock: RunClock
var heading := Vector3.FORWARD ## the way tonight's front travels: it comes from the other side
var tonight: Array[StringName] = []:
	set(v):
		tonight = v
		if clock:
			clock.rise_scale = SURGE if v.has(&"surge") else 1.0
		_sync_debris()

var _plan: Array = []
var _night := 0
var _cycle: Array[float] = [] ## seconds of each lull, squall, lull, ... tonight
var _streaks := {} ## {player: CPUParticles3D}, the wind's white streaks round them
var _steam_puffs := {} ## {player: CPUParticles3D}, the Surge steam round them
var _cone := WindCone.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _fog := 0.0
var _due := 0.0
var _spot := 0
var _strike_in := STRIKE_EVERY
var _scanned := 0
var _best := {} ## {position}: the highest conductor the scan has found
var _debris: StormDebris


## For each night, 1..NIGHTS, its fronts: clear, one primary, a primary with an optional modifier, then two fronts.
## No primary repeats on consecutive nights.
static func schedule(run_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["weather", run_seed])
	var primaries: Array[StringName] = SHELTER + RELOCATE
	var out := []
	var prev: Array = []
	for n in range(1, RunClock.NIGHTS + 1):
		var fronts: Array[StringName] = []
		var pool := primaries.filter(func(f: StringName) -> bool: return not prev.has(f))
		match n:
			1:
				pass
			2:
				fronts.append(_pick(rng, pool) as StringName)
			3:
				var p := _pick(rng, pool) as StringName
				fronts.append(p)
				if rng.randf() < 0.5:
					fronts.append(_pick(rng, _mods_for(p)) as StringName)
			4:
				var p := _pick(rng, pool) as StringName
				fronts.append(p)
				if rng.randf() < 0.5:
					fronts.append(_pick(rng, _mods_for(p)) as StringName)
				else:
					fronts.append(_pick(rng, pool.filter(func(o: StringName) -> bool: return o != p and _compatible(p, o))) as StringName)
			5:
				if rng.randf() < 0.7:
					var pairs := []
					for s: StringName in SHELTER:
						for r: StringName in RELOCATE:
							if not prev.has(s) and not prev.has(r) and _compatible(s, r):
								pairs.append([s, r])
					var pair: Array = _pick(rng, pairs)
					fronts.append(pair[0] as StringName)
					fronts.append(pair[1] as StringName)
				else:
					var p := _pick(rng, pool) as StringName
					fronts.append(p)
					fronts.append(_pick(rng, _mods_for(p)) as StringName)
		out.append(fronts)
		prev = fronts.filter(func(f: StringName) -> bool: return primaries.has(f))
	return out


static func _pick(rng: RandomNumberGenerator, pool: Array) -> Variant:
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _compatible(a: StringName, b: StringName) -> bool:
	for c: Array in CLASHES:
		if c.has(a) and c.has(b):
			return false
	return true


static func _mods_for(primary: StringName) -> Array:
	return MODIFIERS.filter(func(m: StringName) -> bool: return _compatible(primary, m))


func _ready() -> void:
	_plan = schedule(city.run_seed)
	_fog = city.environment.fog_density
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	_cone.gust = strength_at
	_cone.length = BOX
	_cone.strength = GUST
	add_child(_cone)
	var sky := FrontSky.new()
	sky.name = &"FrontSky"
	sky.weather = self
	add_child(sky)
	if _spots.is_empty():
		var reach := int(STRIKE_REACH / STRIKE_STEP)
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				if x * x + z * z <= reach * reach:
					_spots.append(Vector2(x, z) * STRIKE_STEP)
	_refresh()
	_sync_debris()


func _exit_tree() -> void:
	clear()
	if is_instance_valid(city):
		city.underwater.set_air_fog_density(_fog)
		clock.rise_scale = 1.0
	_debris = null


## Puts out tonight's fronts, squall cycle and fog: a restart starts in a calm lull.
func clear() -> void:
	var none: Array[StringName] = []
	tonight = none
	_cycle.clear()
	_best = {}
	_scanned = 0
	_strike_in = STRIKE_EVERY
	Sight.reach = INF
	if is_instance_valid(city):
		city.underwater.set_air_fog_density(_fog)


## Storm Debris exists as a child only while tonight has that front.
func _sync_debris() -> void:
	var want := tonight.has(&"debris")
	if want and (_debris == null or not is_instance_valid(_debris)):
		_debris = StormDebris.new()
		_debris.name = &"StormDebris"
		_debris.city = city
		_debris.clock = clock
		_debris.weather = self
		add_child(_debris)
	elif want:
		_debris.city = city
		_debris.clock = clock
		_debris.weather = self
	elif is_instance_valid(_debris):
		_debris.queue_free()
		_debris = null


## A new night brings its own fronts.
func _refresh() -> void:
	if clock.night == _night:
		return
	_night = clock.night
	var fronts: Array[StringName] = []
	fronts.assign(_plan[_night - 1])
	tonight = fronts
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["front", city.run_seed, _night])
	heading = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
	_cycle.clear()
	var breath := RandomNumberGenerator.new()
	breath.seed = hash(["squall", city.run_seed, _night])
	var at := 0.0
	var end := float(clock.durations.get(RunClock.NIGHT, 150.0)) + SQUALL_MAX
	while at < end:
		var lull := breath.randf_range(LULL_MIN, LULL_MAX)
		_cycle.append(lull)
		at += lull
		var gale := breath.randf_range(SQUALL_MIN, SQUALL_MAX)
		_cycle.append(gale)
		at += gale


## On the horizon: from midday of its day.
func visible() -> bool:
	return not tonight.is_empty() and clock.phase != RunClock.DAWN \
		and (clock.phase != RunClock.DAY or clock.phase_progress() >= 0.5)


## Blowing: from dusk to dawn.
func active() -> bool:
	return not tonight.is_empty() and (clock.phase == RunClock.DUSK or clock.phase == RunClock.NIGHT)


func heat_active() -> bool:
	return active() and tonight.has(&"heat")


## 0.1 at the waterline, 1 from ALTITUDE_FULL above it.
func strength_at(y: float) -> float:
	return clampf((y - city.flood.level) / ALTITUDE_FULL, 0.1, 1.0)


## Body damage and exposure: 0.55 at the waterline, 1 from ALTITUDE_FULL above it.
func body_strength_at(y: float) -> float:
	return 0.5 + 0.5 * strength_at(y)


## Tonight's weather breath: &"squall", or &"lull"/&"telegraph" in its last TELEGRAPH seconds.
func squall() -> StringName:
	if not active() or clock.phase != RunClock.NIGHT:
		return &"lull"
	var t := clock.phase_progress() * float(clock.durations.get(RunClock.NIGHT, 0.0))
	var at := 0.0
	for i in _cycle.size():
		var span: float = _cycle[i]
		if t < at + span:
			if i % 2 == 1:
				return &"squall"
			return &"telegraph" if at + span - t <= TELEGRAPH else &"lull"
		at += span
	return &"lull"


## Gust force as a share of full strength: none when tonight's weather is not blowing.
func gust() -> float:
	if not active():
		return 0.0
	return 1.0 if squall() == &"squall" else LULL_GUST


## Dusk ramps the weather from 0 to 1; night keeps it at 1.
func ramp() -> float:
	match clock.phase:
		RunClock.DUSK:
			return clock.phase_progress()
		RunClock.NIGHT:
			return 1.0
	return 0.0


func _physics_process(dt: float) -> void:
	_refresh()
	var on := active()
	var power := gust() * ramp()
	var players := get_tree().get_nodes_in_group(&"player")
	_world_wide(on, players)
	_tell_wind(players, on)
	_surge_steam(players, on, dt)
	_cone.blowing = on and tonight.has(&"wind")
	_cone.force_scale = power
	if _cone.blowing:
		_cone.global_basis = Basis.looking_at(heading)
	if not on:
		_best = {} # a scan does not outlast its night
		_scanned = 0
		_strike_in = STRIKE_EVERY
		return
	var rain := tonight.has(&"rain") or tonight.has(&"thunder")
	if rain or tonight.has(&"heat") or tonight.has(&"cold"):
		_due += SIDE * SIDE * dt / TICK # a share of the box each frame, the whole of it each TICK
		while _due >= 1.0:
			_due -= 1.0
			_spot = (_spot + 1) % (SIDE * SIDE)
			for p: Player in players:
				_patch(p.global_position, rain, power)
	if tonight.has(&"thunder"):
		_scan(ceili(players.size() * _spots.size() * dt / STRIKE_EVERY), players)
		_strike_in -= dt
		if _strike_in <= 0.0:
			strike()


## What has no place: the fog and the heat on the forges. The fog is as thick as the highest player is high.
# ponytail: one fog for the whole world; per-place would need it in the look and in Sight
func _world_wide(on: bool, players: Array) -> void:
	var high := city.flood.level
	for p: Player in players:
		high = maxf(high, p.global_position.y)
	var s := strength_at(high)
	var fog := on and tonight.has(&"fog")
	city.underwater.set_air_fog_density(_fog + (FOG * s if fog else 0.0))
	Sight.reach = FOG_SIGHT / s if fog else INF


## The first thing a ray finds looking down at (x, z) from well over `y`, or {}.
func _down(x: float, z: float, y: float) -> Dictionary:
	return _drop(Vector3(x, y + 60.0, z), Vector3(x, maxf(y - BOX, city.flood.level), z))


## The first thing straight down from `from` to `to`, or {}: a raft or a part by physics, the city by its voxels, which
## have no collision past 40 m from a viewer.
func _drop(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	var hit := city.get_world_3d().direct_space_state.intersect_ray(_ray)
	var ground: Dictionary = city.world.raycast(from, Vector3.DOWN, from.y - to.y)
	if not ground.is_empty() and (hit.is_empty() or ground.position.y > hit.position.y):
		ground.collider = city.world
		return ground
	return hit


## Rain wets, heat dries and warms, and cold chills the wet, of what the sky sees at one place in the box round `at`,
## each as hard as that place is high, in the night's gust and dusk ramp.
func _patch(at: Vector3, rain: bool, power: float) -> void:
	var x := snappedf(at.x, STEP) + (_spot % SIDE - SIDE / 2 + 0.5) * STEP
	var z := snappedf(at.z, STEP) + (_spot / SIDE - SIDE / 2 + 0.5) * STEP
	var hit := _down(x, z, at.y)
	if hit.is_empty() or power <= 0.0:
		return
	var s := strength_at(hit.position.y)
	if rain: # the skin only
		city.world.add_element_box(Transform3D(Basis(), hit.position - hit.normal * 0.25), Vector3(STEP / 2.0, 0.3, STEP / 2.0),
			{"wetness": 1.0}, LIFE, RAIN_RATE * s * power)
	if tonight.has(&"heat"): # deeper: what has soaked in creeps straight back out, and warmth below leaks into the skin
		var deep := Transform3D(Basis(), hit.position - hit.normal * DEEP)
		var half := Vector3(STEP / 2.0, DEEP + 0.05, STEP / 2.0)
		city.world.add_element_box(deep, half, {"wetness": 0.0}, LIFE, DRY_RATE * s * power)
		city.world.add_element_box(deep, half, {"temperature": HEAT}, LIFE, HEAT_RATE * s * power, 1) # warms; never quenches
	if tonight.has(&"cold"):
		_chill(hit, s, power)


## Cold on the wet quarters of a patch only: frost grows on anything below zero, and would ice every dry roof.
func _chill(hit: Dictionary, s: float, power: float) -> void:
	for q in QUARTERS:
		var spot := hit.duplicate()
		spot.position = hit.position + q * (STEP / 2.0) # ponytail: taken to be as high as the middle; a step in it is missed
		var skin := Surface.read_hit(city, spot, false)
		if skin.wetness > DAMP or skin.frost > 0.1:
			city.world.add_element_box(Transform3D(Basis(), spot.position - hit.normal * DEEP), Vector3(STEP / 4.0, DEEP + 0.05, STEP / 4.0),
				{"temperature": COLD}, LIFE, COLD_RATE * s * power, -1) # chills; never warms what is colder


## White streaks round each player while the wind front telegraphs or blows.
func _tell_wind(players: Array, on: bool) -> void:
	var phase := squall()
	var show := on and tonight.has(&"wind") and (phase == &"telegraph" or phase == &"squall")
	var seen := {}
	for p: Player in players:
		seen[p] = true
		var s: CPUParticles3D = _streaks.get(p)
		if s == null or not is_instance_valid(s):
			s = _make_streaks()
			_streaks[p] = s
		s.global_transform = Transform3D(Basis.looking_at(heading), p.global_position + Vector3.UP)
		s.emitting = show
	for p in _streaks.keys():
		if seen.has(p) and is_instance_valid(p):
			continue
		var s: CPUParticles3D = _streaks[p]
		if is_instance_valid(s):
			s.queue_free()
		_streaks.erase(p)


## During a Surge squall, scalding steam fills roofed hollows within SURGE_BAND of the flood: it hurts the player there
## and marks them with dark red-orange steam.
func _surge_steam(players: Array, on: bool, dt: float) -> void:
	var scalding := on and tonight.has(&"surge") and squall() == &"squall"
	var seen := {}
	for p: Player in players:
		seen[p] = true
		var above := p.global_position.y - city.flood.level
		var scalded := scalding and above >= 0.0 and above <= SURGE_BAND \
			and not city.world.raycast(p.global_position, Vector3.UP, SURGE_ROOF).is_empty()
		var ps: CPUParticles3D = _steam_puffs.get(p)
		if ps == null or not is_instance_valid(ps):
			ps = _make_steam()
			_steam_puffs[p] = ps
		ps.global_position = p.global_position + Vector3.UP
		ps.emitting = scalded
		if scalded:
			p.hurt(SURGE_STEAM * body_strength_at(p.global_position.y) * dt)
	for p in _steam_puffs.keys():
		if seen.has(p) and is_instance_valid(p):
			continue
		var ps: CPUParticles3D = _steam_puffs[p]
		if is_instance_valid(ps):
			ps.queue_free()
		_steam_puffs.erase(p)


func _make_steam() -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	ps.name = &"SurgeSteam"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.25, 0.25, 0.25)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.7, 0.18, 0.04, 0.75)
	mesh.material = look
	ps.mesh = mesh
	ps.amount = 16
	ps.lifetime = 0.8
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ps.emission_box_extents = Vector3(0.8, 0.9, 0.8)
	ps.direction = Vector3.UP
	ps.spread = 25.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = 0.5
	ps.initial_velocity_max = 1.5
	ps.local_coords = false
	add_child(ps)
	return ps


func _make_streaks() -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.05, 0.7, 0.05)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(1, 1, 1, 0.85)
	mesh.material = look
	ps.mesh = mesh
	ps.amount = 24
	ps.lifetime = 0.5
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = 1.5
	ps.direction = Vector3(0, 0, -1)
	ps.spread = 10.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = 6.0
	ps.initial_velocity_max = 10.0
	ps.particle_flag_align_y = true
	ps.local_coords = false
	add_child(ps)
	return ps


## Looks at `n` more places for the highest steel or soaked surface within reach of a player.
func _scan(n: int, players: Array) -> void:
	var last := mini(_scanned + n, players.size() * _spots.size())
	while _scanned < last:
		var p: Player = players[_scanned / _spots.size()]
		var o := _spots[_scanned % _spots.size()]
		_scanned += 1
		var hit := _down(p.global_position.x + o.x, p.global_position.z + o.y, p.global_position.y)
		if hit.is_empty() or (not _best.is_empty() and hit.position.y <= _best.position.y):
			continue
		var s := Surface.read_hit(city, hit)
		var m: int = s.material
		if m == Mat.RUBBER:
			continue
		if m == Mat.STEEL or m == Mat.RUSTED_STEEL or float(s.wetness) >= WET_CONDUCT:
			_best = hit


## Lightning, now: picks the highest steel or soaked surface or wet body in the open near a player, warns there for
## STRIKE_TELEGRAPH seconds, then resolves at that spot.
func strike() -> void:
	var players := get_tree().get_nodes_in_group(&"player")
	_scan(players.size() * _spots.size(), players)
	var hit: Dictionary = _best.duplicate()
	var at: Vector3 = hit.get("position", Vector3.INF)
	for b: Node3D in players:
		var chem: ChemBody = b.chem
		var head := b.global_position + Vector3.UP
		if chem.wet <= ChemBody.WRITE or (at != Vector3.INF and head.y <= at.y) or not _near(head, players):
			continue
		if _drop(head + Vector3.UP * 60.0, head).is_empty(): # nothing over it
			at = head
			hit = {}
	_best = {}
	_scanned = 0
	_strike_in = STRIKE_SQUALL if squall() == &"squall" else STRIKE_EVERY
	if at == Vector3.INF:
		return
	strike_warned.emit(at)
	_crackle(at)
	get_tree().create_timer(STRIKE_TELEGRAPH).timeout.connect(_resolve_strike.bind(at, hit))


## The bolt at `at`: craters or charges the target, then shocks bodies and wet or steel floors round it.
func _resolve_strike(at: Vector3, hit: Dictionary) -> void:
	if not is_inside_tree():
		return
	var is_surface := not hit.is_empty()
	var surface := hit
	if not is_surface:
		surface = _floor_under(at)
	var material := int(Surface.read_hit(city, surface).material) if not surface.is_empty() else -1
	var spot: Vector3 = at if is_surface or surface.is_empty() else surface.position
	var cratered := false
	if not surface.is_empty():
		if material == Mat.RUBBER:
			city.charged_rubber.charge(at, 2.0)
		elif material == Mat.STEEL or material == Mat.RUSTED_STEEL:
			city.world.add_element_sphere(spot, 1.5, {"charge": 1.0}, 0.5, 20.0)
		else:
			city.world.add_element_sphere(spot, 1.5, {"charge": 1.0}, 0.5, 20.0) # spark: oil detonates in Task 12
			city.world.explode(spot, CRATER, 4, 600)
			cratered = true
	_bolt(at)
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD:
			continue
		var floor_s := _floor_surface(p)
		if int(floor_s.get("material", -1)) == Mat.RUBBER:
			continue
		var d := _body_distance(p, at)
		var strength := body_strength_at(p.global_position.y)
		if d <= BOLT_REACH:
			## The strike's own crater already chipped this player, so the bolt subtracts Blast.CHIP to keep the total BOLT.
			p.hurt(BOLT * strength - (Blast.CHIP if cratered else 0.0))
		elif d <= PULSE_REACH and _conducts(floor_s):
			p.hurt(PULSE * strength)


## The first surface straight below `at` within two metres.
func _floor_under(at: Vector3) -> Dictionary:
	return _drop(at, at + Vector3.DOWN * 2.0)


## What `p` is standing on, as Surface.read sees it; {} in the air or water.
func _floor_surface(p: Player) -> Dictionary:
	var under := p.floor_contact()
	if under.is_empty():
		return {}
	return Surface.read(city, under.get("collider"), -1, under.get("position", p.global_position))


## Whether a surface carries the shock wavefront: steel, or anything wet.
func _conducts(s: Dictionary) -> bool:
	var m := int(s.get("material", -1))
	return m == Mat.STEEL or m == Mat.RUSTED_STEEL or float(s.get("wetness", 0.0)) >= WET_CONDUCT


## Distance from `at` to the player's vertical capsule segment.
func _body_distance(p: Player, at: Vector3) -> float:
	var feet := p.global_position
	var closest_y := clampf(at.y, feet.y, feet.y + BODY_HEIGHT)
	return Vector3(feet.x, closest_y, feet.z).distance_to(at)


## Blue crackle marking a strike's target for STRIKE_TELEGRAPH seconds.
func _crackle(at: Vector3) -> void:
	var ps := CPUParticles3D.new()
	ps.name = &"StrikeCrackle"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.35, 0.04)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.35, 0.65, 1.0, 0.9)
	mesh.material = look
	ps.mesh = mesh
	ps.amount = 20
	ps.lifetime = 0.25
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = 0.6
	ps.direction = Vector3.UP
	ps.spread = 180.0
	ps.gravity = Vector3.ZERO
	ps.initial_velocity_min = 0.5
	ps.initial_velocity_max = 2.5
	ps.local_coords = false
	add_child(ps)
	ps.global_position = at
	get_tree().create_timer(STRIKE_TELEGRAPH).timeout.connect(ps.queue_free)


func _near(at: Vector3, players: Array) -> bool:
	return players.any(func(p: Player) -> bool:
		return Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() <= STRIKE_REACH)


## The flash of a strike.
func _bolt(at: Vector3) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.15, 60.0, 0.15)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.85, 0.9, 1.0)
	mesh.material = look
	m.mesh = mesh
	m.position = at + Vector3.UP * 30.0
	city.add_child(m)
	get_tree().create_timer(0.15).timeout.connect(m.queue_free)
