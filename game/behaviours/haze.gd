class_name Haze
## Smoke and dust hanging in the air for a while: what climbers cannot see through.

static var _clouds: Array = [] ## [centre, radius, until (seconds)]


static func add(at: Vector3, radius: float, seconds: float) -> void:
	if _clouds.size() >= 256:
		var now := _now()
		_clouds = _clouds.filter(func(c: Array) -> bool: return c[2] >= now) # the gone ones first
		if _clouds.size() >= 256:
			_clouds.pop_front()
	_clouds.append([at, radius, _now() + seconds])


## Whether a cloud lies across the line from `a` to `b`.
static func blocks(a: Vector3, b: Vector3) -> bool:
	var now := _now()
	var ab := b - a
	var len2 := ab.length_squared()
	for c: Array in _clouds:
		if c[2] < now:
			continue
		var t := clampf((c[0] - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0 else 0.0
		if (a + ab * t).distance_to(c[0]) < c[1]:
			return true
	return false


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
