class_name RunClock
extends Node
## The days of a run: NIGHTS cycles of day, dusk, night and dawn; each dawn leads into the next day, and the last one is
## the rescue. The flood rises through each night by that night's RISES, and stays; each dawn leaves floating things
## round the players.

signal phase_changed(phase: int)
signal rescued ## once, at the dawn after the last night

enum { DAY, DUSK, NIGHT, DAWN }

const NIGHTS := 5
const RISES: Array[float] = [22.0, 32.0, 42.0, 42.0, 42.0] ## metres the flood rises in each night
const RISE_SHARE := 125.0 / 150.0 ## of the night: the water is up before the night is over
const FLOTSAM := 6 ## pieces washed up round each player at a dawn, within the debris budget
const FLOTSAM_REACH := 60.0 ## metres from the player they lie within
const FLOTSAM_MATS: Array[int] = [Mat.FOAM, Mat.TIMBER] ## materials washed up at dawn

@export var flood: Flood:
	set(v):
		flood = v
		_sync_flood_harmful()
@export var city: CityWorld ## where dawn flotsam washes up; none without it
@export var durations := {DAY: 300.0, DUSK: 60.0, NIGHT: 150.0}

var phase := DAY:
	set(v):
		if v == phase:
			return
		phase = v
		_sync_flood_harmful()
		if _silent:
			return
		_left = durations.get(v, 0.0)
		if v == NIGHT and flood:
			_begin_night_rise()
			flood.rise_to(flood.level + rise(), _left * RISE_SHARE)
		phase_changed.emit(v)

var night := 1 ## the cycle being played, 1..NIGHTS
var rise_scale := 1.0 ## tonight's rise is this many times its own: a surge front
var running := false
var _left := 0.0
var _silent := false
var _rise_from := 0.0 ## flood level before this cycle's night rise
var _rise_night := -1 ## night _rise_from belongs to


func start() -> void:
	running = true
	phase = DAY
	_left = durations[DAY]
	_sync_flood_harmful()


func _sync_flood_harmful() -> void:
	if flood:
		flood.harmful = phase == NIGHT


func _process(dt: float) -> void:
	if not running:
		return
	_left -= dt
	if _left <= 0.0:
		if phase < NIGHT:
			phase = phase + 1
		else:
			_dawn()


## This cycle's rise.
func rise() -> float:
	return RISES[night - 1] * rise_scale


## Dawn, and then the next day, or the rescue after the last night.
func _dawn() -> void:
	phase = DAWN
	if city:
		_wash_up()
	if night < NIGHTS:
		night += 1
		phase = DAY
	else:
		running = false
		rescued.emit()


## Large buoyant chunks on open water round each player, while there is room for them: nothing is evicted.
func _wash_up() -> void:
	var rng := RandomNumberGenerator.new() # the seed's: the same dawn washes up the same
	rng.seed = hash(["flotsam", city.run_seed, night])
	for p: Player in get_tree().get_nodes_in_group(&"player"):
		var left := FLOTSAM
		for i in FLOTSAM * 5: # tries: some land in a building
			if left == 0 or city.debris.piece_count() >= TerrainDebris.MAX_PIECES:
				break
			var at := p.global_position + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(4.0, FLOTSAM_REACH)
			at.y = city.flood.level + 0.25
			if city.generator.is_solid(at) or city.world.get_density(at) > 0.0:
				continue
			city.debris.spawn_floating(at, FLOTSAM_MATS[rng.randi() % FLOTSAM_MATS.size()])
			left -= 1


## Seconds left in this phase.
func left() -> float:
	return _left


## Elapsed fraction of the current phase in [0.0, 1.0]. Returns 0.0 before start() in DAY, 1.0 at DAWN.
func phase_progress() -> float:
	if phase == DAWN:
		return 1.0
	var dur := float(durations.get(phase, 0.0))
	if dur <= 0.0:
		return 1.0
	if not running and _left <= 0.0 and phase == DAY:
		return 0.0
	return clampf(1.0 - _left / dur, 0.0, 1.0)


## Sets phase (clamped to DAY..DAWN) and elapsed fraction (clamped to 0.0..1.0).
## When `silent` is true, updates phase, remaining time and flood level without emitting `phase_changed`
## (used by creative-mode time scrubbing so visual inspection does not end the run or stack flood rises).
func set_phase_progress(target_phase: int, progress: float, silent := false) -> void:
	var p := clampi(target_phase, DAY, DAWN)
	var frac := clampf(progress, 0.0, 1.0)
	var new_left := 0.0 if p == DAWN else float(durations.get(p, 0.0)) * (1.0 - frac)
	if silent:
		_silent = true
		phase = p
		_silent = false
		_left = new_left
		_scrub_flood(p, frac)
		return
	var changed := p != phase
	if changed:
		_silent = true
		phase = p
		_silent = false
	_left = new_left
	if changed:
		if phase == NIGHT and flood:
			_begin_night_rise()
			flood.rise_to(flood.level + rise(), _left * RISE_SHARE)
		phase_changed.emit(phase)


func _begin_night_rise() -> void:
	_rise_from = flood.level
	_rise_night = night


## Snaps the flood to where this cycle's rise has got to at `target_phase` / `progress`.
func _scrub_flood(target_phase: int, progress: float) -> void:
	if flood == null:
		return
	if _rise_night != night:
		_rise_from = flood.level
		_rise_night = night
	var amount := 0.0
	if target_phase == NIGHT:
		amount = rise() * clampf(progress / RISE_SHARE, 0.0, 1.0)
	elif target_phase == DAWN:
		amount = rise()
	flood.rise_to(_rise_from + amount, 0.0)


## Advances or rewinds elapsed run time by `delta_seconds`, clamping to [DAY 0.0, DAWN].
func step_time(delta_seconds: float, silent := false) -> void:
	var order := [DAY, DUSK, NIGHT]
	var total := 0.0
	var elapsed := 0.0
	var reached := false
	for p in order:
		var dur := maxf(float(durations.get(p, 0.0)), 0.0)
		if not reached:
			if phase == p:
				elapsed += dur * phase_progress()
				reached = true
			elif phase > p:
				elapsed += dur
		total += dur
	if phase == DAWN:
		elapsed = total
	var target := clampf(elapsed + delta_seconds, 0.0, total)
	if target >= total:
		set_phase_progress(DAWN, 1.0, silent)
		return
	var acc := 0.0
	for p in order:
		var dur := maxf(float(durations.get(p, 0.0)), 0.0)
		if dur > 0.0 and target < acc + dur:
			set_phase_progress(p, (target - acc) / dur, silent)
			return
		acc += dur
	set_phase_progress(DAWN, 1.0, silent)
