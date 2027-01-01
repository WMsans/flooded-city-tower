class_name Wounds
extends RefCounted
## What one player has lost, kept apart by what caused it. Falls stay; every other type fades once it stops coming.

enum { FALL, BURN, FROST, FLOOD, SHOCK, POISON, BRUISE, COUNT }

const FADE_DELAY := 3.0 ## seconds after the last hit of a type before it starts to fade
const FADE := 1.0 ## HP/s a type fades at without its remedy

var _lost := PackedFloat64Array()
var _wait := PackedFloat64Array() ## seconds left before each type fades


func _init() -> void:
	_lost.resize(COUNT)
	_wait.resize(COUNT)


func add(type: int, amount: float) -> void:
	if amount <= 0.0:
		return
	_lost[type] += amount
	_wait[type] = FADE_DELAY


func of(type: int) -> float:
	return _lost[type]


func total() -> float:
	var sum := 0.0
	for v in _lost:
		sum += v
	return sum


func clear() -> void:
	_lost.fill(0.0)
	_wait.fill(0.0)


## Fades every type but falls. `rate_for(type) -> HP/s` is only asked about types that are fading now.
func step(dt: float, rate_for: Callable) -> void:
	for type in COUNT:
		if type == FALL or _lost[type] <= 0.0:
			continue
		var late := dt - _wait[type]
		_wait[type] = maxf(-late, 0.0)
		if late > 0.0:
			_lost[type] = maxf(_lost[type] - float(rate_for.call(type)) * late, 0.0)


## What healing can reach: everything but flood.
func healable() -> float:
	var sum := 0.0
	for type in COUNT:
		if type != FLOOD:
			sum += _lost[type]
	return sum


## Mends falls first, then whichever other type is largest. Never flood.
func heal(amount: float) -> void:
	var type := FALL
	while amount > 0.0 and type >= 0:
		var mended := minf(amount, _lost[type])
		_lost[type] -= mended
		amount -= mended
		type = _largest_healable()


func _largest_healable() -> int:
	var best := -1
	for type in COUNT:
		if type != FLOOD and _lost[type] > 0.0 and (best < 0 or _lost[type] > _lost[best]):
			best = type
	return best
