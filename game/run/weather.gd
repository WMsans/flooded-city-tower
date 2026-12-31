class_name Weather
extends Node
## The night's weather fronts, seeded by the run. Each shows on the horizon from midday, blows from dusk to dawn at
## uniform strength everywhere (Night 1 at 0.45x intro strength, Nights 2-5 at 1.0x), and works on the world round
## every player.

signal strike_warned(at: Vector3) ## a bolt has picked its spot and will land after STRIKE_TELEGRAPH seconds
signal strike_resolved(at: Vector3) ## the bolt has landed at `at`

const FRONTS: Array[StringName] = [&"cold", &"thunder", &"heat", &"tempest"]
const CLASHES: Array = [[&"cold", &"heat"], [&"thunder", &"heat"]] ## never both in one night
const NIGHT1_SCALE := 0.45 ## Night 1 gentle intro multiplier; Nights 2-5 run at 1.0
const TELEGRAPH := 2.0 ## seconds of warning at the end of each lull
const LULL_MIN := 10.0
const LULL_MAX := 14.0
const SQUALL_MIN := 15.0
const SQUALL_MAX := 20.0
const LULL_GUST := 0.25 ## of full gust in a lull or telegraph
const HEADING_SLEW_RAD := deg_to_rad(25.0) ## rad/s Tempest wind rotates toward next squall heading during lulls
const TICK := 1.0 ## seconds in which the whole box round a player is worked over once
const BOX := 40.0 ## metres a side of that box
const STEP := 2.0 ## metres between the places rain and heat look down at
const SIDE := int(BOX / STEP)
const RAIN_RATE := 4.5 ## per second on each patch, for LIFE
const PLAYER_RAIN_WET := 0.28 ## per second directly soaking unroofed players in Thunderstorm
const DRY_RATE := 14.0
const LIFE := 0.1 ## seconds a patch of rain, heat or cold lasts: one chemistry tick
const STRIKE_TELEGRAPH := 2.0 ## seconds a blue crackle marks the target before the bolt lands
const STRIKE_EVERY := 9.0
const STRIKE_SQUALL := 5.5 ## seconds between strikes during a squall
const STRIKE_NIGHT1_EVERY := 15.0
const STRIKE_NIGHT1_SQUALL := 10.0
const BOLT := 55.0 ## HP for a direct hit at full intensity
const PULSE := 22.0 ## HP for a shock wavefront along wet or steel floor at full intensity
const CRATER := 2.0 ## metres of roof blasted away by a strike
const BOLT_REACH := 2.0 ## metres from the strike a player takes the direct bolt
const PULSE_REACH := 9.0 ## metres from the strike a wet or steel floor carries the shock
const ROD_MIN_DIST := 4.0 ## metres: minimum distance for a player-built sacrificial Steel lightning rod
const ROD_MAX_DIST := 15.0
const ROD_MIN_ABOVE := 2.0 ## metres higher than the player a built Steel rod must stand
const ROD_STEP := 2.0
const ROOF_CHECK_RAY := 28.0 ## metres straight up checked for overhead roof
const THICK_CONDUCTION_XZ := 5.0 ## horizontal metres for vertical shock conduction down thick buildings
const WET_CONDUCT := 0.3 ## wetness at which a surface conducts enough to draw lightning
const OIL_CONDUCT := 0.2 ## oil threshold that draws lightning onto oiled roofs/bodies
const FROST_INSULATE := 0.5 ## frost threshold that breaks wet electrical conductivity
const STRIKE_CELL := 2.0 ## metres per cell for repeated-strike degradation tracking
const BODY_HEIGHT := 1.8 ## player capsule height, for distance to the bolt
const COLD := -15.0 ## what cold pulls the wet the sky sees toward
const HEAT := 45.0 ## what heat pulls everything the sky sees toward
const COLD_RATE := 14.0 ## per second on each patch
const HEAT_RATE := 8.0
const QUENCH_EVERY := 0.5 ## seconds between Blizzard squall exposed-fire quenching passes
const QUENCH_BOX := 16.0 ## metres around each player to scan burning voxels during Blizzard squalls
const QUENCH_MAX := 24
const QUENCH_ROOF_RAY := 28.0
const FLARE_EVERY := 0.4 ## seconds between Heatwave flare superheating stamps around players
const FLARE_RADIUS := 5.0 ## metres around each player superheated during Heatwave flares
const FLARE_TEMP := 160.0 ## C target temperature for flare superheating
const FLARE_RATE := 18.0
const CRYO_EXEMPT_REACH := 6.0 ## metres from a live Cryo-Vault core exempt from flare superheating
const FLARE_IGNITE_EVERY := 3.0 ## seconds between dry flammable flare ignition pulses
const FLARE_IGNITE_RADIUS := 10.0
const FLARE_IGNITE_TEMP := 260.0
const FLAMMABLE_MATS: Array[int] = [Mat.TIMBER, Mat.OVERGROWTH, Mat.FOLIAGE, Mat.FUEL]
const DAMP := 0.3 ## wetter than this, or already frosted, cold works on it
const DEEP := 0.75 ## metres: the middle of the layer heat and cold work on, from just over the surface to 1.5 m in
const QUARTERS: Array[Vector3] = [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5)] ## of STEP
const GUST := 2800.0 ## N on each square metre of a body's face at full squall strength (WindCone.strength)

@export var city: CityWorld
@export var clock: RunClock
var heading := Vector3.FORWARD ## the way tonight's front travels: it comes from the other side
var tonight: Array[StringName] = []:
	set(v):
		tonight = v
		_sync_debris()

var _plan: Array = []
var _night := 0
var _cycle: Array[float] = [] ## seconds of each lull, squall, lull, ... tonight
var _target_heading := Vector3.FORWARD
var _prev_squall := &"lull"
var _squall_index := 0
var _cone := WindCone.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _due := 0.0
var _spot := 0
var _quench_cd := 0.0
var _flare_cd := 0.0
var _ignite_cd := 0.0
var _flare_rng := RandomNumberGenerator.new()
var _strike_in := STRIKE_EVERY
var _strike_hits := {} ## Vector3i 2 m cell -> strike count tonight (degrades Rubber & built H5 Steel)
var _active_telegraphs: Array[Dictionary] = [] ## [{"at": Vector3, "left": float}]
var _strike_rng := RandomNumberGenerator.new()
var _debris: StormDebris


## For each night, 1..NIGHTS, its fronts: Night 1 single intro front, Nights 2-3 single non-repeating fronts,
## Nights 4-5 distinct compatible pairs.
static func schedule(run_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["weather", run_seed])
	var all_pairs := []
	for i in FRONTS.size():
		for j in range(i + 1, FRONTS.size()):
			if _compatible(FRONTS[i], FRONTS[j]):
				all_pairs.append([FRONTS[i], FRONTS[j]])
	var out := []
	var prev: Array = []
	for n in range(1, RunClock.NIGHTS + 1):
		var fronts: Array[StringName] = []
		match n:
			1:
				fronts.append(_pick(rng, FRONTS) as StringName)
			2, 3:
				var pool := FRONTS.filter(func(f: StringName) -> bool: return not prev.has(f))
				fronts.append(_pick(rng, pool) as StringName)
			4:
				var pool := all_pairs.filter(func(pair: Array) -> bool:
					return not prev.has(pair[0]) or not prev.has(pair[1]))
				var chosen: Array = _pick(rng, pool)
				fronts.append(chosen[0] as StringName)
				fronts.append(chosen[1] as StringName)
			5:
				var pool := all_pairs.filter(func(pair: Array) -> bool:
					return not (prev.has(pair[0]) and prev.has(pair[1])))
				var chosen: Array = _pick(rng, pool)
				fronts.append(chosen[0] as StringName)
				fronts.append(chosen[1] as StringName)
		out.append(fronts)
		prev = fronts.duplicate()
	return out


static func _pick(rng: RandomNumberGenerator, pool: Array) -> Variant:
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _compatible(a: StringName, b: StringName) -> bool:
	for c: Array in CLASHES:
		if c.has(a) and c.has(b):
			return false
	return true


func _ready() -> void:
	_plan = schedule(city.run_seed)
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	_cone.gust = func(_y: float) -> float: return 1.0
	_cone.length = BOX
	_cone.strength = GUST
	add_child(_cone)
	_refresh()
	_sync_debris()


func _exit_tree() -> void:
	clear()
	_debris = null


## Puts out tonight's fronts, squall cycle and sight reach: a restart starts in a calm lull.
func clear() -> void:
	var none: Array[StringName] = []
	tonight = none
	_cycle.clear()
	_target_heading = heading
	_prev_squall = &"lull"
	_squall_index = 0
	_quench_cd = 0.0
	_flare_cd = 0.0
	_ignite_cd = 0.0
	_strike_hits.clear()
	_active_telegraphs.clear()
	_clear_telegraph_shudder()
	_strike_in = _next_strike_interval()
	Sight.reach = INF


## Storm Debris exists as a child only while tonight has Tempest.
func _sync_debris() -> void:
	var want := tonight.has(&"tempest")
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
	_target_heading = heading
	_prev_squall = &"lull"
	_squall_index = 0
	_quench_cd = 0.0
	_flare_cd = 0.0
	_ignite_cd = 0.0
	_strike_hits.clear()
	_active_telegraphs.clear()
	_clear_telegraph_shudder()
	_strike_in = _next_strike_interval()
	_flare_rng.seed = hash(["heat_flare", city.run_seed, _night])
	_strike_rng.seed = hash(["thunder", city.run_seed, _night])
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


func heat_flare_active() -> bool:
	return active() and tonight.has(&"heat") and squall() == &"squall"


## Night 1 runs at NIGHT1_SCALE; Nights 2-5 run at full 1.0 strength everywhere.
func night_scale() -> float:
	return NIGHT1_SCALE if clock != null and clock.night == 1 else 1.0


## Flat weather intensity across all altitudes: night_scale() ramped smoothly across Dusk.
func intensity() -> float:
	return night_scale() * ramp() if active() else 0.0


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
	var power := intensity()
	var sq := squall()
	var players := get_tree().get_nodes_in_group(&"player")
	if on and tonight.has(&"tempest"):
		if _prev_squall == &"squall" and sq != &"squall":
			_squall_index += 1
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(["wind_rot", city.run_seed, _night, _squall_index])
			var dir_sign := -1.0 if rng.randf() < 0.5 else 1.0
			var rot := dir_sign * deg_to_rad(rng.randf_range(90.0, 135.0))
			_target_heading = _target_heading.rotated(Vector3.UP, rot).normalized()
		if sq == &"lull":
			var diff := heading.signed_angle_to(_target_heading, Vector3.UP)
			if absf(diff) > 1e-4:
				var step := clampf(diff, -HEADING_SLEW_RAD * dt, HEADING_SLEW_RAD * dt)
				heading = heading.rotated(Vector3.UP, step).normalized()
	_prev_squall = sq
	_cone.blowing = on and tonight.has(&"tempest")
	_cone.force_scale = gust() * power
	if _cone.blowing:
		_cone.global_basis = Basis.looking_at(heading)
	if not on:
		if not _active_telegraphs.is_empty():
			_active_telegraphs.clear()
			_clear_telegraph_shudder()
		_strike_in = _next_strike_interval()
		return
	var rain := tonight.has(&"thunder")
	if rain or tonight.has(&"heat") or tonight.has(&"cold"):
		_due += SIDE * SIDE * dt / TICK # a share of the box each frame, the whole of it each TICK
		while _due >= 1.0:
			_due -= 1.0
			_spot = (_spot + 1) % (SIDE * SIDE)
			for p: Player in players:
				_patch(p.global_position, rain, power)
	if tonight.has(&"cold") and sq == &"squall":
		_quench_exposed_fires(players, dt, power)
	if heat_flare_active():
		_heat_flare_superheat(players, dt, power)
	if tonight.has(&"thunder"):
		_wet_exposed_players(players, dt, power)
		_update_telegraphs(players, dt)
		_strike_in -= dt
		if _strike_in <= 0.0:
			strike()
	elif not _active_telegraphs.is_empty():
		_active_telegraphs.clear()
		_clear_telegraph_shudder()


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
## at uniform flat intensity across all altitudes.
func _patch(at: Vector3, rain: bool, power: float) -> void:
	var x := snappedf(at.x, STEP) + (_spot % SIDE - SIDE / 2 + 0.5) * STEP
	var z := snappedf(at.z, STEP) + (_spot / SIDE - SIDE / 2 + 0.5) * STEP
	var hit := _down(x, z, at.y)
	if hit.is_empty() or power <= 0.0:
		return
	if rain: # the skin only
		city.world.add_element_box(Transform3D(Basis(), hit.position - hit.normal * 0.25), Vector3(STEP / 2.0, 0.3, STEP / 2.0),
			{"wetness": 1.0}, LIFE, RAIN_RATE * power)
	if tonight.has(&"heat"): # deeper: what has soaked in creeps straight back out, and warmth below leaks into the skin
		var deep := Transform3D(Basis(), hit.position - hit.normal * DEEP)
		var half := Vector3(STEP / 2.0, DEEP + 0.05, STEP / 2.0)
		city.world.add_element_box(deep, half, {"wetness": 0.0}, LIFE, DRY_RATE * power)
		city.world.add_element_box(deep, half, {"temperature": HEAT}, LIFE, HEAT_RATE * power, 1) # warms; never quenches
	if tonight.has(&"cold"):
		_chill(hit, power)


## Cold on the wet quarters (and open water) of a patch only: frost grows on anything below zero, and would ice every dry roof.
func _chill(hit: Dictionary, power: float) -> void:
	for q in QUARTERS:
		var spot := hit.duplicate()
		spot.position = hit.position + q * (STEP / 2.0) # ponytail: taken to be as high as the middle; a step in it is missed
		var skin := Surface.read_hit(city, spot, true)
		if skin.wetness > DAMP or skin.frost > 0.1 or int(skin.material) == Mat.WATER:
			city.world.add_element_box(Transform3D(Basis(), spot.position - hit.normal * DEEP), Vector3(STEP / 4.0, DEEP + 0.05, STEP / 4.0),
				{"temperature": COLD}, LIFE, COLD_RATE * power, -1) # chills; never warms what is colder


## Blizzard squalls snuff unshielded, unroofed player fires while sparing live Landmarks and sheltered hearths.
func _quench_exposed_fires(players: Array, dt: float, power: float) -> void:
	_quench_cd -= dt
	if _quench_cd > 0.0 or power <= 0.0:
		return
	_quench_cd = QUENCH_EVERY
	for node in players:
		var p := node as Player
		if p == null or p.state == Player.DEAD:
			continue
		var box := AABB(p.global_position - Vector3.ONE * QUENCH_BOX, Vector3.ONE * QUENCH_BOX * 2.0)
		for bp: Vector3 in city.world.get_burning_points(box, QUENCH_MAX):
			if city.landmarks != null and city.landmarks.source_at(bp, Landmark.LIVE + 1.0) != null:
				continue
			var probe := bp + Vector3.UP * 0.3
			if city.world.raycast(probe, Vector3.UP, QUENCH_ROOF_RAY).is_empty() and not WindCone.sheltered(city, probe, heading):
				city.world.add_element_sphere(bp, 0.75, {"temperature": -25.0, "frost": 0.45}, 0.3, 12.0 * power)


## Heatwave flares superheat terrain voxels around players (even under roofs) except near live Cryo-Vaults, and
## periodically pulse ignition heat onto dry exposed flammables.
func _heat_flare_superheat(players: Array, dt: float, power: float) -> void:
	if power <= 0.0:
		return
	_flare_cd -= dt
	if _flare_cd <= 0.0:
		_flare_cd = FLARE_EVERY
		for node in players:
			var p := node as Player
			if p == null or p.state == Player.DEAD or _near_cryo(p.global_position):
				continue
			city.world.add_element_box(Transform3D(Basis(), p.global_position), Vector3.ONE * FLARE_RADIUS,
				{"temperature": FLARE_TEMP}, FLARE_EVERY, FLARE_RATE * power, 1)
	_ignite_cd -= dt
	if _ignite_cd <= 0.0:
		_ignite_cd = FLARE_IGNITE_EVERY
		for node in players:
			var p := node as Player
			if p == null or p.state == Player.DEAD or _near_cryo(p.global_position):
				continue
			for _i in 8:
				var ang := _flare_rng.randf() * TAU
				var r := sqrt(_flare_rng.randf()) * FLARE_IGNITE_RADIUS
				var hit := _down(p.global_position.x + cos(ang) * r, p.global_position.z + sin(ang) * r, p.global_position.y)
				if hit.is_empty():
					continue
				var s := Surface.read_hit(city, hit, true)
				if FLAMMABLE_MATS.has(int(s.material)) and float(s.wetness) < 0.2:
					city.world.add_element_sphere(hit.position, 0.8,
						{"temperature": FLARE_IGNITE_TEMP, "fire_strength": 0.45}, 0.3, 12.0 * power)
					break


## True when a player's FLARE_RADIUS box around `at` would overlap any live Cryo-Vault sanctuary (LIVE sphere + margin).
func _near_cryo(at: Vector3) -> bool:
	if is_inside_tree():
		var toy_reach := FLARE_RADIUS + 3.0
		for node in get_tree().get_nodes_in_group(&"cryo_toy"):
			if node is CryoTankToy:
				var c := node as CryoTankToy
				if c.is_active_cooling() and c.global_position.distance_to(at) <= toy_reach:
					return true
	if city == null or city.landmarks == null:
		return false
	var pad := Landmark.LIVE + 1.0
	var reach := maxf(CRYO_EXEMPT_REACH, FLARE_RADIUS + pad)
	for child in city.landmarks.get_children():
		if child is Landmark:
			var l := child as Landmark
			if not l.alive or l.kind != &"cryo":
				continue
			var d := (l.global_position - at).abs()
			if maxf(d.x, maxf(d.y, d.z)) <= reach:
				return true
	return false


func _next_strike_interval() -> float:
	var in_squall := squall() == &"squall"
	if clock != null and clock.night == 1:
		return STRIKE_NIGHT1_SQUALL if in_squall else STRIKE_NIGHT1_EVERY
	return STRIKE_SQUALL if in_squall else STRIKE_EVERY


func _wet_exposed_players(players: Array, dt: float, power: float) -> void:
	if power <= 0.0:
		return
	for node in players:
		var p := node as Player
		if p == null or p.state == Player.DEAD or p.chem == null:
			continue
		if p.chem.oiled > OIL_CONDUCT:
			continue
		if city.world.raycast(p.global_position + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY).is_empty():
			p.chem.add(&"wet", PLAYER_RAIN_WET * power * dt)


func _update_telegraphs(players: Array, dt: float) -> void:
	for i in range(_active_telegraphs.size() - 1, -1, -1):
		var entry: Dictionary = _active_telegraphs[i]
		entry.left = float(entry.left) - dt
		if float(entry.left) <= 0.0:
			_active_telegraphs.remove_at(i)
	for node in players:
		var p := node as Player
		if p == null or not p.is_local or p.camera_feel == null:
			continue
		var near := false
		for entry: Dictionary in _active_telegraphs:
			if _body_distance(p, entry.at as Vector3) <= PULSE_REACH:
				near = true
				break
		if near and p.state != Player.DEAD:
			p.camera_feel.set_shudder(&"lightning_telegraph", 0.35, 0.25)
		else:
			p.camera_feel.clear_shudder(&"lightning_telegraph")


func _clear_telegraph_shudder() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p != null and p.is_local and p.camera_feel != null:
			p.camera_feel.clear_shudder(&"lightning_telegraph")


## Lightning, now: evaluates per-player local priority (1: built Steel rod, 2: player's roof/perch/body, 3: nearby
## conductor fallback), deduplicates targets across co-op players, warns for STRIKE_TELEGRAPH seconds, then resolves.
func strike() -> void:
	_strike_in = _next_strike_interval()
	var players := get_tree().get_nodes_in_group(&"player")
	var picked_spots: Array[Vector3] = []
	for node in players:
		var p := node as Player
		if p == null or p.state == Player.DEAD:
			continue
		var pick := _pick_strike_target(p)
		if pick.is_empty():
			continue
		var at: Vector3 = pick.at
		var duplicate := false
		for prev: Vector3 in picked_spots:
			if prev.distance_to(at) <= BOLT_REACH:
				duplicate = true
				break
		if duplicate:
			continue
		picked_spots.append(at)
		var hit: Dictionary = pick.hit
		_active_telegraphs.append({"at": at, "left": STRIKE_TELEGRAPH})
		strike_warned.emit(at)
		get_tree().create_timer(STRIKE_TELEGRAPH).timeout.connect(_resolve_strike.bind(at, hit))


## Checks both the raw raycast point and one Surface.NEAR step inward so exterior hit points match Built cells.
func _is_built_hit(hit: Dictionary, pos: Vector3) -> bool:
	if city.built.has(pos):
		return true
	if hit.has("normal"):
		return city.built.has(pos - (hit.normal as Vector3) * Surface.NEAR)
	return false


func _pick_strike_target(p: Player) -> Dictionary:
	var pos := p.global_position
	# Priority 1: Player-built sacrificial Steel / Rusted Steel lightning rod within 4..15 m and >= 2 m above player.
	var best_rod := {}
	var r_steps := int(ROD_MAX_DIST / ROD_STEP)
	for ix in range(-r_steps, r_steps + 1):
		for iz in range(-r_steps, r_steps + 1):
			var ox := float(ix) * ROD_STEP
			var oz := float(iz) * ROD_STEP
			var dist_sq := ox * ox + oz * oz
			if dist_sq < ROD_MIN_DIST * ROD_MIN_DIST or dist_sq > ROD_MAX_DIST * ROD_MAX_DIST:
				continue
			var hit := _down(pos.x + ox, pos.z + oz, pos.y + 30.0)
			if hit.is_empty() or hit.position.y < pos.y + ROD_MIN_ABOVE:
				continue
			if not best_rod.is_empty() and hit.position.y <= best_rod.position.y:
				continue
			if not _is_built_hit(hit, hit.position):
				continue
			var s := Surface.read_hit(city, hit, true)
			var m := int(s.material)
			if m == Mat.STEEL or m == Mat.RUSTED_STEEL:
				best_rod = hit
	if not best_rod.is_empty():
		return {"at": best_rod.position, "hit": best_rod}

	# Priority 2: Player's own overhead roof (including Rubber / Oil / Fuel / Steel / wet) or exposed perch/body.
	var roof_hit := city.world.raycast(pos + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY)
	if not roof_hit.is_empty():
		var top_y := maxf(float(roof_hit.position.y) + 120.0, 320.0)
		var sky_top := _drop(Vector3(pos.x, top_y, pos.z), Vector3(pos.x, float(roof_hit.position.y) - 1.0, pos.z))
		if not sky_top.is_empty():
			var s := Surface.read_hit(city, sky_top, true)
			var m := int(s.material)
			if m == Mat.RUBBER or m == Mat.STEEL or m == Mat.RUSTED_STEEL or m == Mat.FUEL \
					or float(s.wetness) >= WET_CONDUCT or float(s.get("oil", 0.0)) >= OIL_CONDUCT:
				return {"at": sky_top.position, "hit": sky_top}
	else:
		var fs := _floor_surface(p)
		var body_draws := p.chem != null and (p.chem.wet >= WET_CONDUCT or p.chem.oiled >= OIL_CONDUCT)
		if body_draws or _conducts(fs) or float(fs.get("oil", 0.0)) >= OIL_CONDUCT:
			return {"at": pos, "hit": {}}

	# Priority 3: Nearest conducting / oiled / fuel fallback within 5..14 m.
	var best_fb := {}
	var best_d := INF
	for _i in 16:
		var ang := _strike_rng.randf() * TAU
		var r := lerpf(5.0, 14.0, _strike_rng.randf())
		var hit := _down(pos.x + cos(ang) * r, pos.z + sin(ang) * r, pos.y)
		if hit.is_empty():
			continue
		var s := Surface.read_hit(city, hit, true)
		var m := int(s.material)
		if _conducts(s) or float(s.get("oil", 0.0)) >= OIL_CONDUCT or m == Mat.FUEL:
			var d := pos.distance_to(hit.position)
			if d < best_d:
				best_d = d
				best_fb = hit
	if not best_fb.is_empty():
		return {"at": best_fb.position, "hit": best_fb}
	return {}


## The bolt at `at`: degrades Rubber/built Steel, craters H1-H4 structurally, sparks Oil, and shocks exposed or
## thick-building-conducted players.
func _resolve_strike(at: Vector3, hit: Dictionary) -> void:
	if not is_inside_tree() or not active() or not tonight.has(&"thunder"):
		return
	var is_surface := not hit.is_empty()
	var surface := hit if is_surface else _floor_under(at)
	var surf_info := Surface.read_hit(city, surface, true) if not surface.is_empty() else {}
	var material := int(surf_info.get("material", -1))
	var spot: Vector3 = at if is_surface or surface.is_empty() else surface.position
	if not surface.is_empty():
		var cell := Vector3i(floori(spot.x / STRIKE_CELL), floori(spot.y / STRIKE_CELL), floori(spot.z / STRIKE_CELL))
		var strikes := int(_strike_hits.get(cell, 0)) + 1
		_strike_hits[cell] = strikes
		if material == Mat.RUBBER:
			city.charged_rubber.charge(spot, 2.5)
			if strikes == 3:
				city.world.add_element_sphere(spot, 1.5, {"temperature": 400.0, "fire_strength": 1.0}, 0.5, 20.0)
			elif strikes >= 4:
				city.world.dig_sphere(spot, 1.5, 2)
		elif material == Mat.STEEL or material == Mat.RUSTED_STEEL:
			city.world.add_element_sphere(spot, 2.0, {"charge": 1.0}, 0.6, 25.0)
			if material == Mat.RUSTED_STEEL:
				city.world.dig_sphere(spot, 1.2, 4)
			elif _is_built_hit(surface, spot) and strikes >= 3:
				city.world.dig_sphere(spot, 1.5, 5)
		elif material == Mat.FUEL:
			# Let dk_voxel chemistry detonate the fuel drum/pool on spark instead of erasing it before the chem tick.
			city.world.add_element_sphere(spot, 2.0, {"charge": 1.0}, 0.6, 25.0)
		else:
			city.world.add_element_sphere(spot, 2.5 if float(surf_info.get("oil", 0.0)) >= OIL_CONDUCT else 2.0,
				{"charge": 1.0}, 0.6, 25.0)
			if float(surf_info.get("oil", 0.0)) >= OIL_CONDUCT:
				# Defer structural cratering past one 10 Hz chemistry tick so Oil coatings detonate instead of vanishing.
				get_tree().create_timer(0.15).timeout.connect(func() -> void:
					if is_inside_tree() and is_instance_valid(city) and city.world != null:
						city.world.dig_sphere(spot, CRATER, 4))
			else:
				city.world.dig_sphere(spot, CRATER, 4)
	for node in get_tree().get_nodes_in_group(&"rubber_toy"):
		if node is RubberBumperToy:
			var pad := node as RubberBumperToy
			if is_instance_valid(pad) and pad.global_position.distance_to(spot) <= PULSE_REACH:
				pad.charge(RubberBumperToy.CHARGE_LIFE)
	strike_resolved.emit(at)
	CameraFeel.shake_at(get_tree(), at, 42.0, 0.52, 0.03, &"lightning")
	var power := intensity()
	var surface_conducts := not surface.is_empty() and _conducts(surf_info)
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD:
			continue
		var floor_s := _floor_surface(p)
		if int(floor_s.get("material", -1)) == Mat.RUBBER:
			continue
		var d := _body_distance(p, at)
		if d <= BOLT_REACH:
			p.hurt(BOLT * power)
			if p.state != Player.DEAD and p.is_local and p.camera_feel != null:
				p.camera_feel.add_trauma(0.55, &"lightning_hit", 1.0)
				var side := 1.0 if randf() < 0.5 else -1.0
				p.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3(deg_to_rad(1.4), 0.0, side * deg_to_rad(3.0)))
		elif d <= PULSE_REACH and _conducts(floor_s):
			_shock_pulse_player(p, power)
		elif surface_conducts and _conducts(floor_s) \
				and Vector2(p.global_position.x - spot.x, p.global_position.z - spot.z).length() <= THICK_CONDUCTION_XZ \
				and spot.y > p.global_position.y + CRATER \
				and not city.world.raycast(p.global_position + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY).is_empty():
			city.world.add_element_sphere(p.global_position, 1.5, {"charge": 1.0}, 0.4, 20.0)
			_shock_pulse_player(p, power)


func _shock_pulse_player(p: Player, power: float) -> void:
	p.hurt(PULSE * power)
	if p.state != Player.DEAD and p.chem != null:
		p.chem.add(&"charged", 0.6)
	if p.state != Player.DEAD and p.is_local and p.camera_feel != null:
		p.camera_feel.add_trauma(0.35, &"lightning_pulse", 0.85)
		var side := 1.0 if randf() < 0.5 else -1.0
		p.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3(deg_to_rad(0.8), 0.0, side * deg_to_rad(2.2)))


## The first surface straight below `at` within two metres.
func _floor_under(at: Vector3) -> Dictionary:
	return _drop(at, at + Vector3.DOWN * 2.0)


## What `p` is standing on, as Surface.read sees it; {} in the air or water.
func _floor_surface(p: Player) -> Dictionary:
	var under := p.floor_contact()
	if under.is_empty():
		return {}
	return Surface.read(city, under.get("collider"), -1, under.get("position", p.global_position))


## Whether a surface carries the shock wavefront: steel, or wet non-rubber unfrozen floor.
func _conducts(s: Dictionary) -> bool:
	var m := int(s.get("material", -1))
	if m == Mat.RUBBER:
		return false
	if m == Mat.STEEL or m == Mat.RUSTED_STEEL:
		return true
	return float(s.get("wetness", 0.0)) >= WET_CONDUCT and float(s.get("frost", 0.0)) <= FROST_INSULATE


## Distance from `at` to the player's vertical capsule segment.
func _body_distance(p: Player, at: Vector3) -> float:
	var feet := p.global_position
	var closest_y := clampf(at.y, feet.y, feet.y + BODY_HEIGHT)
	return Vector3(feet.x, closest_y, feet.z).distance_to(at)
