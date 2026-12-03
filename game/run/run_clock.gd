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
		_left = durations.get(v, 0.0)
		if v == NIGHT:
			flood.rise_to(flood.level + RISE, _left * RISE_SHARE)
		phase_changed.emit(v)

var running := false
var _left := 0.0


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
