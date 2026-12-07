class_name RunClock
extends Node
## The day of a run: day, dusk, night, then dawn, where the run ends. The flood rises 6 m through the night, and stays.

signal phase_changed(phase: int)

enum { DAY, DUSK, NIGHT, DAWN }

const RISE := 6.0 ## metres the flood rises in a night
const RISE_SHARE := 150.0 / 180.0 ## of the night: the water is up before the night is over

@export var flood: Flood
@export var durations := {DAY: 300.0, DUSK: 60.0, NIGHT: 180.0}

var phase := DAY:
	set(v):
		if v == phase:
			return
		phase = v
		if _silent:
			return
		_left = durations.get(v, 0.0)
		if v == NIGHT and flood:
			flood.rise_to(flood.level + RISE, _left * RISE_SHARE)
		phase_changed.emit(v)

var running := false
var _left := 0.0
var _silent := false


func start() -> void:
	running = true
	phase = DAY
	_left = durations[DAY]


func _process(dt: float) -> void:
	if not running or phase == DAWN:
		return
	_left -= dt
	if _left <= 0.0:
		phase = phase + 1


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
## When `silent` is true, updates phase and remaining time without emitting `phase_changed` or triggering flood rise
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
		return
	var changed := p != phase
	if changed:
		_silent = true
		phase = p
		_silent = false
	_left = new_left
	if changed:
		if phase == NIGHT and flood:
			flood.rise_to(flood.level + RISE, _left * RISE_SHARE)
		phase_changed.emit(phase)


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
