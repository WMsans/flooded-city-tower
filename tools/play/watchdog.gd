extends Node
## The playground's watchdog: every physics frame it looks at every part in the `kept` group (and the hand, when it has
## one) and flags what a player would call broken. Each (part, kind) is flagged once. The thresholds are the knobs.

signal flagged(kind: StringName, part: Node, detail: String)

const MAX_SPEED := 60.0 ## m/s
const MAX_SPIN := 40.0 ## rad/s
const KILL_Y := -50.0
const MAX_DRIFT := 0.05 ## m between a welded part's node and where its assembly holds it
const DRIFT_FRAMES := 6 ## ...for this many frames in a row: the frame a glue snaps the build, the nodes catch up on the next sync
const JITTER_REVERSALS := 6 ## velocity reversals...
const JITTER_WINDOW := 0.5 ## ...within this many seconds
const JITTER_MIN_SPEED := 0.1 ## m/s: slower than this is resting, not shaking
const IDLE_DEVICE := 3.0 ## s a pushing device may be on without its build moving IDLE_MOVE
const IDLE_MOVE := 0.2 ## m
const PUSHERS := [&"Fan", &"Rocket", &"Wheel", &"Balloon"] ## device classes that should move their build

var bonds: BondServer
var hand: UltraHand:
	set(h):
		hand = h
		if h:
			h.bonded.connect(_on_bonded)
			if h.has_signal(&"refused"):
				h.refused.connect(func() -> void: _flag(&"refused", h.part if is_instance_valid(h.part) else self, "the hand refused or let go: %s" % h.get(&"last_why")))
var expect_release := false ## set by the play around drop/throw/glue, so an asked-for release is not flagged
var flags: Array[Dictionary] = [] ## {kind, part, detail, frame}

var _done := {} ## [part id, kind] -> true
var _last_v := {} ## part -> Vector3
var _drifting := {} ## part -> frames in a row its node was off
var _reversals := {} ## part -> Array of frames a reversal happened on
var _device_on := {} ## device -> [frames on, body position when switched on]
var _preview_other: Node = null
var _was_holding := false
var _held: Node = null
var _frame := 0


func _physics_process(dt: float) -> void:
	_frame += 1
	for p: Node in get_tree().get_nodes_in_group(&"kept"):
		if p is RigidBody3D and is_instance_valid(p) and p.is_inside_tree():
			_check_part(p, dt)
	_check_hand()


func _check_part(p: RigidBody3D, dt: float) -> void:
	var b: RigidBody3D = bonds.body_of(p) if bonds and bonds.body_of(p) else p
	var xf := b.global_transform
	if not xf.origin.is_finite() or not xf.basis.x.is_finite():
		_flag(&"nan", p, "transform is not finite")
		return
	var v := b.linear_velocity
	if v.length() > MAX_SPEED:
		_flag(&"speed", p, "%.0f m/s" % v.length())
	if b.angular_velocity.length() > MAX_SPIN:
		_flag(&"spin", p, "%.0f rad/s" % b.angular_velocity.length())
	if xf.origin.y < KILL_Y:
		_flag(&"fell", p, "y = %.0f" % xf.origin.y)
	if bonds and bonds.get_parts(p).size() > 1 and v.length() < 0.5: # moving, a node may trail its body a frame
		var gap := p.global_position.distance_to(bonds.get_part_transform(p).origin)
		_drifting[p] = _drifting.get(p, 0) + 1 if gap > MAX_DRIFT else 0
		if _drifting[p] >= DRIFT_FRAMES:
			_flag(&"drift", p, "its node is %.2f m from where its build holds it" % gap)
	# Jitter: the velocity flipping direction again and again.
	var last: Vector3 = _last_v.get(p, Vector3.ZERO)
	if v.length() > JITTER_MIN_SPEED and last.length() > JITTER_MIN_SPEED and v.dot(last) < 0.0:
		var r: Array = _reversals.get_or_add(p, [])
		r.append(_frame)
		while not r.is_empty() and r[0] < _frame - int(JITTER_WINDOW / dt):
			r.pop_front()
		if r.size() >= JITTER_REVERSALS:
			_flag(&"jitter", p, "%d reversals in %.1f s" % [r.size(), JITTER_WINDOW])
	_last_v[p] = v
	# A pushing device that is on but gets nowhere.
	for c in p.get_children():
		if c is TkDevice and PUSHERS.any(func(n: StringName) -> bool: return c.get_script() and c.get_script().get_global_name() == n):
			if c.active:
				var on: Array = _device_on.get_or_add(c, [0, b.global_position])
				on[0] += 1
				if on[0] * dt > IDLE_DEVICE and b.global_position.distance_to(on[1]) < IDLE_MOVE:
					_flag(&"idle_device", p, "%s on for %.0f s, its build moved %.2f m" % [c.get_script().get_global_name(), IDLE_DEVICE, b.global_position.distance_to(on[1])])
			else:
				_device_on.erase(c)


func _check_hand() -> void:
	if hand == null:
		return
	var holding := hand.is_holding()
	if _was_holding and not holding and not expect_release:
		var anchored := is_instance_valid(_held) and bonds and bonds.is_anchored(_held) # anchoring lets go by design
		if not anchored:
			_flag(&"dropped", _held if is_instance_valid(_held) else self, "the hold ended without the play asking (last_why %s)" % hand.get(&"last_why"))
	_was_holding = holding
	_held = hand.part if holding else null
	var cand := hand.get_bond_candidate() if holding else {}
	_preview_other = cand.get(&"other", null) if not cand.is_empty() else null


func _on_bonded(part: RigidBody3D, other: RigidBody3D, _point: Vector3, _normal: Vector3) -> void:
	if _preview_other != null and is_instance_valid(_preview_other) and other != _preview_other:
		_flag(&"glue_mismatch", part, "glued to %s; the preview a frame earlier showed %s" % [other.name, _preview_other.name])


func _flag(kind: StringName, part: Node, detail: String) -> void:
	var key := [part.get_instance_id(), kind]
	if kind != &"dropped" and _done.has(key):
		return
	_done[key] = true
	flags.append({kind = kind, part = part, detail = detail, frame = _frame})
	flagged.emit(kind, part, detail)
