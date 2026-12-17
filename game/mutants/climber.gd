class_name Climber
extends Mutant
## The mutant of every night: it swims up out of the flood and crawls up any surface that is not slick, toward the
## nearest player it can see. Slick walls shed it. The chewers among them bite through what stands square in their way,
## and through whatever else stops them long enough, but never steel, nothing at or under the waterline, and nothing that
## holds much of the city up.

const SPEED := 6.0 ## m/s crawling
const CHEW_SPEED := 4.0 ## a chewer's: they are the slower ones
const SWIM_SPEED := 2.5
const STAND := 0.45 ## metres from the body's middle to the surface it clings to
const FEEL := 1.1 ## how far it feels for that surface
const CHEW_AFTER := 10.0 ## seconds without getting 0.5 m closer before a chewer bites what is not square in its way
const CHEW_TIME: Array[float] = [0.5, 1.0, 4.0, 10.0, INF] ## seconds a bite takes, by hardness 1..5
const CHEW_RADIUS := 0.6
const DROP := 3.5 ## metres of floor below within which a chewer lets go: from rest it lands unhurt even on steel
const CHEW_LOOSEN_MAX := 8.0 ## m3: a bite that would drop more than this is never taken
const BALK := 3.0 ## seconds a chewer leaves off after a bite it would not or could not take
const SENSE_EVERY := 0.25 ## seconds a surface's reading is kept

var role: StringName = &"climber" ## or &"chewer"
var normal := Vector3.UP ## of the surface it clings to

var _dir := Vector3.FORWARD
var _out := Vector3.ZERO ## on a ceiling: the way out from under it (the face it came from faces this way)
var _best := INF ## the nearest it has been to its target
var _stalled := 0.0 ## seconds since it got nearer
var _still := 0.0 ## seconds it has crawled without getting away from _stood
var _stood := Vector3.ZERO
var _chew := 0.0 ## seconds into the bite
var _balk := 0.0
var _seen := {} ## a surface's reading by where it is (0.5 m cells of the touched point), for SENSE_EVERY seconds
var _seen_at := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	super()
	_ray.exclude = [get_rid()]
	_ray.collision_mask = 1


func _move(dt: float) -> void:
	_balk -= dt
	_progress(dt)
	var depth := city.flood.depth_at(global_position) if city else -1.0
	match mode:
		LOOSE:
			gravity_scale = 1.0
			if depth > 0.3:
				mode = SWIM
			else:
				_land()
		SWIM:
			if (Engine.get_physics_frames() + get_instance_id()) % 2 == 0:
				_swim(depth)
		CRAWL:
			if (Engine.get_physics_frames() + get_instance_id()) % 2 == 0: # 30 Hz, half of them each frame: it keeps its velocity between
				_crawl(dt * 2.0)


## Getting closer, or for how long it has not.
func _progress(dt: float) -> void:
	if target == null:
		return
	var d := global_position.distance_to(target.global_position)
	if d < _best - 0.5:
		_best = d
		_stalled = 0.0
	else:
		_stalled += dt


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _land() -> void:
	if _loose > 0.0 or linear_velocity.length() > 3.0:
		return
	var hit := _cast(global_position, global_position + Vector3.DOWN * FEEL)
	if not hit.is_empty():
		normal = hit.normal
		mode = CRAWL


## Toward the target on the water, and onto the first wall that way it can hold. Under a raft or a deck it goes out
## from under it, away from them, to come back at its side.
func _swim(depth: float) -> void:
	gravity_scale = 0.0
	if depth < 0.0:
		mode = LOOSE
		return
	var to := (target.global_position - global_position) if target else Vector3.ZERO
	to.y = 0.0
	var dir := to.normalized() if to.length() > 0.5 or target == null else _way() # straight below them: any way
	var under := target != null and not _cast(global_position, global_position + Vector3.UP * 1.5).is_empty()
	if under:
		dir = -dir
	var v := dir * SWIM_SPEED + _drift()
	v.y = clampf((city.flood.level - 0.4 - global_position.y) * 2.0, -2.0, 2.0)
	linear_velocity = v
	if dir == Vector3.ZERO or under:
		return
	for h: float in [0.0, 0.35, 0.6]: # at its middle, and at the waterline, where a raft's side is
		var from := global_position + Vector3.UP * h
		var wall := _cast(from, from + dir * FEEL)
		if not wall.is_empty() and not _is_slick(wall):
			global_position = wall.position + wall.normal * STAND
			normal = wall.normal
			_dir = Vector3.UP
			mode = CRAWL
			return


## A way of its own, for when the target gives none (straight above it).
func _way() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, get_instance_id() % 8 * TAU / 8.0)


func _crawl(dt: float) -> void:
	gravity_scale = 0.0
	var under := _cast(global_position, global_position - normal * FEEL)
	if under.is_empty(): # over an edge: feel round it, from beyond the edge back under it, for the next face
		var from := global_position + _dir * 0.5 - normal * (STAND + 0.4)
		under = _cast(from, from - _dir * 1.4)
		if under.is_empty():
			mode = LOOSE
			return
		global_position = under.position + under.normal * STAND # round onto it
		_set_normal(under.normal)
	elif under.normal.angle_to(normal) > deg_to_rad(35.0): # at an edge, on its rounding: onto that
		global_position = under.position + under.normal * STAND
		_set_normal(under.normal)
	var gap: float = (under.position - global_position).length()
	var hold: Vector3 = _carry(under) + _drift() - under.normal * (gap - STAND) * 6.0 # how it stays put to chew
	if role == &"chewer" and target:
		var aim := target.global_position + Vector3.UP * 0.5 - global_position
		# Level with them, on a wall it can bite (or in its hole in one) that goes on above between: there is no over to
		# climb, so through.
		var through: bool = under.normal.y < 0.7 and absf(aim.y) < 1.0 and _bite_time(under) < INF \
				and _goes_on(Vector3(aim.x, 0.0, aim.z).normalized())
		var ahead_of := aim.normalized()
		var way := _cast(global_position, global_position + aim.limit_length(FEEL))
		# What shuts it off: a wall or a roof square between. The face it holds is its road, unless the way is through it,
		# or it is the roof over the target.
		var shut: bool = not way.is_empty() and way.normal.y > -0.7 and way.normal.dot(ahead_of) < -0.6 \
				and (through or way.normal.dot(under.normal) < 0.8 or (under.normal.y > 0.7 and aim.y < 0.0))
		# Stopped: whatever its body runs into shuts it off too, head or feet in its own hole, where no ray from its middle
		# looks. A floor only when it is going down into it, unless it is going through: then a lip underfoot is in the way.
		_still += dt
		if global_position.distance_to(_stood) > 0.3:
			_stood = global_position
			_still = 0.0
		var bump := _bumps(ahead_of * 0.3) if _still > 0.5 else {}
		if not bump.is_empty() and (through or bump.normal.y < 0.7 or bump.normal.dot(ahead_of) < -0.6):
			way = bump
			shut = true
		if shut and aim.y < 1.0 and _gnaw(way, dt): # not with the target up above: that it climbs to
			linear_velocity = hold
			return
		if through:
			linear_velocity = aim.normalized() * CHEW_SPEED + _drift()
			return
	if under.normal.y < 0.7 and _is_slick(under): # a slick wall or underside: it cannot hold on
		var up := under.duplicate()
		up.position = (under.position as Vector3) + Vector3.UP * CHEW_RADIUS * 0.5 # a bite up into it, not along it
		if _stalled > CHEW_AFTER and _gnaw(up, dt):
			linear_velocity = hold # its jaws are in it
		else:
			mode = LOOSE
		return
	_set_normal(under.normal)
	var to := (target.global_position - global_position) if target else Vector3.ZERO
	if role == &"chewer" and target and normal.y < 0.5 and to.y <= 0.0 and Vector2(to.x, to.z).length() < 1.5 \
			and not _cast(global_position, global_position + Vector3.DOWN * DROP).is_empty():
		var seen := _cast(global_position, target.global_position + Vector3.UP * 0.5)
		if seen.is_empty() or seen.collider == target:
			mode = LOOSE # in the room with them, on a wall or the ceiling: drop
			linear_velocity = Vector3.ZERO # it lets go, it does not leap
			return
	if normal.y < -0.3 and _out == Vector3.ZERO and to.y > 0.5: # it came up under this one, off no wall: any way out
		var away := Vector3(-to.x, 0.0, -to.z)
		_out = away.normalized() if away.length() > 0.1 else _way()
	if normal.y < -0.3 and _out != Vector3.ZERO and (to.y > 0.5 or role != &"chewer"):
		to = _out # under a ceiling with the target above it: the way is out to its edge
	var dir := _along(to)
	var ahead := _cast(global_position, global_position + dir * 0.8)
	var turns: bool = not ahead.is_empty() and ahead.normal.angle_to(normal) > deg_to_rad(35.0)
	var slick: bool = turns and _is_slick(ahead) and ahead.normal.y < 0.7
	if not ahead.is_empty() and (slick or not turns) and _stalled > CHEW_AFTER and _gnaw(ahead, dt):
		linear_velocity = hold
		return
	if turns and not slick:
		_set_normal(ahead.normal) # a wall ahead: up it
		dir = _along(to)
	_dir = dir
	var go := (CHEW_SPEED if role == &"chewer" else SPEED) if target else 0.0
	linear_velocity = dir * go - normal * (gap - STAND) * 6.0 + _carry(under) + _drift()


## Whether there is wall well above it `toward` the target, seen from outside: a lip it can climb over has none.
func _goes_on(toward: Vector3) -> bool:
	var above := global_position + Vector3.UP * 1.5
	return not _cast(above - toward * FEEL, above + toward * FEEL).is_empty()


## What its body runs into going `motion`, as a ray would report it: the rim of its own bite catches head or feet.
func _bumps(motion: Vector3) -> Dictionary:
	var k := KinematicCollision3D.new()
	if not test_move(global_transform, motion, k):
		return {}
	return {"position": k.get_position(), "normal": k.get_normal(), "collider": k.get_collider()}


## `to` laid flat on the surface it clings to. On a wall with the target behind it, or straight at it, the way is up; for
## a chewer well above them with the wall going on higher still, down to their level, if it can bite through there.
func _along(to: Vector3) -> Vector3:
	var d := to - normal * to.dot(normal)
	var wall := absf(normal.y) < 0.7
	if wall and (to.dot(normal) < -0.3 * to.length() or d.length() < 0.2 * to.length()):
		d = Vector3.UP - normal * normal.y # the target is behind the wall, or straight at it: up and over
		if role == &"chewer" and to.y < -1.5:
			var toward := Vector3(to.x, 0.0, to.z).normalized()
			var low := global_position + Vector3.UP * (to.y + 0.5) # the face at their level
			var face := _cast(low, low + toward * FEEL)
			if not face.is_empty() and _bite_time(face) < INF and _goes_on(toward):
				d = -d
	return d.normalized() if d.length() > 0.01 else _dir


## The surface it clings to now faces `n`. Going from a wall onto a ceiling, it remembers which way is out.
func _set_normal(n: Vector3) -> void:
	if n.y < -0.3 and normal.y >= -0.3:
		_out = Vector3(normal.x, 0.0, normal.z).normalized()
	elif n.y >= -0.3:
		_out = Vector3.ZERO
	normal = n


## Seconds a chewer's bite into `hit` takes, terrain or a part, by hardness; INF for what it never bites.
func _bite_time(hit: Dictionary) -> float:
	if role != &"chewer" or _balk > 0.0 or (hit.position as Vector3).y - CHEW_RADIUS <= city.flood.level:
		return INF
	var body := hit.collider as RigidBody3D
	if body:
		if city.bodies.fragment_of(body) == null:
			return INF
		var low := body.get_node_or_null(^"VoxelMesh") as MeshInstance3D
		if low and (body.global_transform * low.get_aabb()).position.y < city.flood.level:
			return INF # the drowned foot of a tower: never
	var hardness := _hardness(hit)
	return CHEW_TIME[hardness - 1] if hardness >= 1 and hardness <= CHEW_TIME.size() else INF


func _hardness(hit: Dictionary) -> int:
	var material: int = _read(hit).material
	return city.world.material_set.materials[material].hardness if material >= 0 else 0


## A chewer's jaws on `hit`: true while there is something there to chew, which it hangs on to until the bite is through.
func _gnaw(hit: Dictionary, dt: float) -> bool:
	var time := _bite_time(hit)
	if time == INF:
		return false
	_chew += dt
	if _chew < time:
		return true
	_chew = 0.0
	var at: Vector3 = hit.position
	var body := hit.collider as RigidBody3D
	var f: VoxelFragment = city.bodies.fragment_of(body) if body else null
	if f == null and city.world.would_loosen(at, CHEW_RADIUS, CHEW_LOOSEN_MAX): # the dry run of dk_voxel's loosening
		_balk = BALK
		return false
	var hardness := _hardness(hit)
	var bite: Dictionary = f.dig_sphere(at, CHEW_RADIUS, hardness) if f else city.world.dig_sphere(at, CHEW_RADIUS, hardness)
	if not bite.get("changed", false):
		_balk = BALK # what is read there is softer than what is there
	return true


func _is_slick(hit: Dictionary) -> bool:
	return (chem != null and chem.oiled > 0.3) or Surface.is_slick(_read(hit))


## What is at a touched point, read once per spot every SENSE_EVERY seconds: the surface check reads chemistry.
func _read(hit: Dictionary) -> Dictionary:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _seen_at > SENSE_EVERY:
		_seen.clear()
		_seen_at = now
	var key := [hit.collider.get_instance_id(), Vector3i((hit.position as Vector3) * 2.0)]
	if not _seen.has(key):
		_seen[key] = Surface.read_hit(city, hit)
	return _seen[key]


func _carry(hit: Dictionary) -> Vector3:
	var b := hit.collider as RigidBody3D
	if b == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(b.get_rid())
	return s.get_velocity_at_local_position(hit.position - b.global_position) if s else Vector3.ZERO
