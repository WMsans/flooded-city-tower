extends Node
## The playground's watchdog: every physics frame it looks at every body in the `kept` group and flags what a player
## would call broken. Each (part, kind) is flagged once. The thresholds are the knobs.

signal flagged(kind: StringName, part: Node, detail: String)

const MAX_SPEED := 60.0 ## m/s
const MAX_SPIN := 40.0 ## rad/s
const KILL_Y := -50.0
const JITTER_REVERSALS := 6 ## velocity reversals...
const JITTER_WINDOW := 0.5 ## ...within this many seconds
const JITTER_MIN_SPEED := 0.1 ## m/s: slower than this is resting, not shaking

var flags: Array[Dictionary] = [] ## {kind, part, detail, frame}

var _done := {} ## [part id, kind] -> true
var _last_v := {} ## part -> Vector3
var _reversals := {} ## part -> Array of frames a reversal happened on
var _frame := 0


func _physics_process(dt: float) -> void:
	_frame += 1
	for p: Node in get_tree().get_nodes_in_group(&"kept"):
		if p is RigidBody3D and is_instance_valid(p) and p.is_inside_tree():
			_check_part(p, dt)


func _check_part(b: RigidBody3D, dt: float) -> void:
	var xf := b.global_transform
	if not xf.origin.is_finite() or not xf.basis.x.is_finite():
		_flag(&"nan", b, "transform is not finite")
		return
	var v := b.linear_velocity
	if v.length() > MAX_SPEED:
		_flag(&"speed", b, "%.0f m/s" % v.length())
	if b.angular_velocity.length() > MAX_SPIN:
		_flag(&"spin", b, "%.0f rad/s" % b.angular_velocity.length())
	if xf.origin.y < KILL_Y:
		_flag(&"fell", b, "y = %.0f" % xf.origin.y)
	# Jitter: the velocity flipping direction again and again.
	var last: Vector3 = _last_v.get(b, Vector3.ZERO)
	if v.length() > JITTER_MIN_SPEED and last.length() > JITTER_MIN_SPEED and v.dot(last) < 0.0:
		var r: Array = _reversals.get_or_add(b, [])
		r.append(_frame)
		while not r.is_empty() and r[0] < _frame - int(JITTER_WINDOW / dt):
			r.pop_front()
		if r.size() >= JITTER_REVERSALS:
			_flag(&"jitter", b, "%d reversals in %.1f s" % [r.size(), JITTER_WINDOW])
	_last_v[b] = v


func _flag(kind: StringName, part: Node, detail: String) -> void:
	var key := [part.get_instance_id(), kind]
	if _done.has(key):
		return
	_done[key] = true
	flags.append({kind = kind, part = part, detail = detail, frame = _frame})
	flagged.emit(kind, part, detail)
