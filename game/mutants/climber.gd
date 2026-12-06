class_name Climber
extends RigidBody3D
## The mutant of the first night: it swims up out of the flood and crawls up any surface that is not slick, toward
## the nearest player or Core, and bites. Slick walls shed it; what stops it long enough, it chews through, but never
## at or under the waterline. It is a rigid body, so springs, blasts, falling slabs and the hand all move it.

signal died(climber: Climber)

enum { SWIM, CRAWL, LOOSE, STUNNED, HELD, DEAD }

const HEALTH := 30.0
const SPEED := 3.0 ## m/s crawling
const SWIM_SPEED := 2.5
const STAND := 0.45 ## metres from the body's middle to the surface it clings to
const FEEL := 1.1 ## how far it feels for that surface
const CHEW_AFTER := 10.0 ## seconds without getting 0.5 m closer before it chews what is in its way
const CHEW_EVERY := 2.0
const CHEW_RADIUS := 0.6
const CHEW_POWER := 3
const BITE := 10.0 ## damage a second to a player, within BITE_REACH
const GNAW_CORE := 4.0 ## the same, to the Core
const BITE_REACH := 1.3
const SLAM := 12.0 ## m/s of landing that hurts
const BLOW := 5.0 ## m/s of a heavy body striking it that hurts
const HEAVY := 80.0 ## kg a body must weigh to hurt by striking
const STRUGGLE := 1.5 ## seconds in a hand before it wriggles free
const STUN := 3.0
const SINK_FOR := 5.0 ## seconds a dead one takes to go
const BURN := 12.0 ## damage a second on fire, once dry
const SHATTER := 200.0 ## N*s of a blow that breaks a frozen one
const SHOCK := 10.0 ## damage of each stun by charge: a charged floor kills a wet climber in three
const SENSE_EVERY := 0.25 ## seconds a surface's reading is kept
const FLEE_FOR := 15.0 ## seconds a retreating one has to reach the water before it simply goes
const KNOCKED := 0.4 ## seconds a blow, a blast or a throw keeps it loose: the impulse lands on the next physics step

@export var city: CityWorld
@export var idle := false ## seeks nothing: it clings, falls, swims and fights as ever, but stays where it is

var mode := LOOSE
var health := HEALTH
var normal := Vector3.UP ## of the surface it clings to
var target: Node3D

var _dir := Vector3.FORWARD
var _out := Vector3.ZERO ## on a ceiling: the way out from under it (the face it came from faces this way)
var _best := INF
var _stalled := 0.0
var _chew := 0.0
var _timer := 0.0
var _retarget := 0.0
var _seen := {} ## a surface's reading by where it is (0.5 m cells of the touched point), for SENSE_EVERY seconds
var _seen_at := 0.0
var _last_v := Vector3.ZERO
var _loose := 0.0 ## seconds it must stay loose
var chem: ChemBody ## its burning, wet, charged and frozen; they come out of the flood wet
var wet: bool: ## wet enough to carry charge and to need drying before it burns
	get:
		return chem != null and chem.wet > ChemBody.WRITE
	set(v):
		if chem:
			chem.wet = 1.0 if v else 0.0
var statue := false ## frozen through: it stands still, and a blow breaks it
var _wind := Vector3.ZERO ## m/s^2 something blows it at
var _wind_until := 0
var fleeing := false
var _flee := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	add_to_group(&"mutant")
	set_meta(&"tk_no_bond", true)
	collision_layer = 4
	collision_mask = 1 # not each other: a crowd that knocks itself off a wall never reaches anything, and costs more
	mass = 80.0
	lock_rotation = true
	continuous_cd = false # costly over dense terrain, and a climber is slow except when thrown
	var slip := PhysicsMaterial.new() # it moves itself every frame: friction would only pin it to what it presses on
	slip.friction = 0.0
	physics_material_override = slip
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_hit)
	_ray.exclude = [get_rid()]
	_ray.collision_mask = 1
	chem = ChemBody.new()
	chem.name = &"Chem"
	chem.city = city
	add_child(chem)
	chem.wet = 1.0
	if city:
		city.world.exploded.connect(_on_blast)


func hurt(amount: float, _kind: StringName) -> void:
	if mode == DEAD or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	if health == 0.0:
		_die()


func stun() -> void:
	if mode != DEAD:
		mode = STUNNED
		_timer = STUN


## Dawn: back to the water, and gone.
func retreat() -> void:
	fleeing = true
	idle = false
	knock()


## Blown at `accel` (m/s^2) for this physics frame and the next: a clinging climber drifts with it, a loose one flies.
func push(accel: Vector3) -> void:
	_wind = accel
	_wind_until = Engine.get_physics_frames() + 2


## Knocked off whatever it clung to, for at least KNOCKED seconds.
func knock() -> void:
	if mode != DEAD and mode != HELD:
		mode = LOOSE if not statue else STUNNED
		_loose = KNOCKED


## Whether it is inside something solid (it should never be).
func inside_geometry() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var shape := (get_node(^"Shape") as CollisionShape3D).shape.duplicate() as CapsuleShape3D
	shape.radius *= 0.6
	shape.height *= 0.6
	q.shape = shape
	q.transform = global_transform
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _physics_process(dt: float) -> void:
	if mode == DEAD:
		return
	if has_meta(&"tk_held"): # in a hand
		if mode != HELD:
			mode = HELD
			_timer = 0.0
		_timer += dt
		if _timer > STRUGGLE:
			_wriggle_free()
		return
	if mode == HELD:
		mode = LOOSE # let go, or thrown
		_loose = KNOCKED
	_loose -= dt
	_retarget -= dt
	if _retarget <= 0.0:
		_retarget = 0.5
		target = null if idle else (_away() if fleeing else _nearest())
	if fleeing:
		_flee += dt
		if mode == SWIM or _flee > FLEE_FOR:
			queue_free()
			return
	_suffer(dt)
	if statue:
		_last_v = linear_velocity # for the blow that breaks it
		return
	_progress(dt)
	var depth := city.flood.depth_at(global_position) if city else -1.0
	match mode:
		STUNNED:
			gravity_scale = 1.0
			_timer -= dt
			if _timer <= 0.0:
				mode = LOOSE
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
	if mode == LOOSE and Engine.get_physics_frames() <= _wind_until:
		linear_velocity += _wind * dt
	_bite(dt)
	_last_v = linear_velocity


## What its states do to it: fire burns it once it is dry, charge stuns it while wet, frost through makes it a statue.
func _suffer(dt: float) -> void:
	if chem.burning > ChemBody.WRITE and (not wet or chem.oiled > 0.2):
		hurt(BURN * dt, &"fire")
	if chem.charged > ChemBody.WRITE and wet and mode != STUNNED and mode != DEAD:
		hurt(SHOCK, &"shock")
		stun()
	if chem.frozen >= 0.99 and not statue:
		statue = true
		mode = STUNNED
		gravity_scale = 1.0
		_timer = INF
	elif statue and chem.frozen < 0.5:
		statue = false
		_timer = 0.0


## Somewhere out in the flood, away from the Core: where a retreating one heads.
func _away() -> Node3D:
	var marker := get_node_or_null(^"Away") as Node3D
	if marker == null:
		marker = Node3D.new()
		marker.name = &"Away"
		marker.top_level = true
		add_child(marker)
		var out := Vector3(global_position.x, 0.0, global_position.z)
		marker.global_position = out.normalized() * (out.length() + 60.0) + Vector3(0, city.flood.level - 2.0, 0)
	return marker


func _nearest() -> Node3D:
	var best: Node3D = null
	var d := INF
	for n in get_tree().get_nodes_in_group(&"player") + get_tree().get_nodes_in_group(&"core"):
		var t := n as Node3D
		if t == null or (t is Player and ((t as Player).state == Player.DOWN or Sight.blocked(global_position + Vector3.UP * 0.5, t.global_position + Vector3.UP))):
			continue # the Core it knows where to find; a player it must see
		var e := global_position.distance_to(t.global_position)
		if e < d:
			d = e
			best = t
	return best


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


func _swim(depth: float) -> void:
	gravity_scale = 0.0
	if depth < 0.0:
		mode = LOOSE
		return
	var to := (target.global_position - global_position) if target else Vector3.ZERO
	to.y = 0.0
	var dir := to.normalized()
	var v := dir * SWIM_SPEED + _drift()
	v.y = clampf((city.flood.level - 0.4 - global_position.y) * 2.0, -2.0, 2.0)
	linear_velocity = v
	if dir != Vector3.ZERO:
		var wall := _cast(global_position, global_position + dir * FEEL)
		if not wall.is_empty() and not _is_slick(wall):
			normal = wall.normal
			_dir = Vector3.UP
			mode = CRAWL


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
	if under.normal.y < 0.7 and _is_slick(under): # a slick wall or underside: it cannot hold on
		if _stalled > CHEW_AFTER:
			var up := under.duplicate()
			up.position = (under.position as Vector3) + Vector3.UP * CHEW_RADIUS * 0.5 # a bite up into it, not along it
			_gnaw(up)
		mode = LOOSE
		return
	_set_normal(under.normal)
	var to := (target.global_position - global_position) if target else Vector3.ZERO
	if normal.y < -0.3 and _out != Vector3.ZERO:
		to = _out # under a ceiling the target is above it: the way is out to its edge
	var dir := _along(to)
	var ahead := _cast(global_position, global_position + dir * 0.8)
	if not ahead.is_empty() and ahead.normal.angle_to(normal) > deg_to_rad(35.0):
		if _is_slick(ahead) and ahead.normal.y < 0.7:
			if _stalled > CHEW_AFTER:
				_chew -= dt
				if _chew <= 0.0:
					_chew = CHEW_EVERY
					_gnaw(ahead)
		else:
			_set_normal(ahead.normal) # a wall ahead: up it
			dir = _along(to)
	elif not ahead.is_empty() and _stalled > CHEW_AFTER:
		_chew -= dt
		if _chew <= 0.0:
			_chew = CHEW_EVERY
			_gnaw(ahead)
	_dir = dir
	var gap: float = (under.position - global_position).length()
	var go := SPEED if target else 0.0
	linear_velocity = dir * go - normal * (gap - STAND) * 6.0 + _carry(under) + _drift()


## `to` laid flat on the surface it clings to. On a wall with the target behind it, or straight at it, the way is up.
func _along(to: Vector3) -> Vector3:
	var d := to - normal * to.dot(normal)
	var wall := absf(normal.y) < 0.7
	if wall and (to.dot(normal) < -0.3 * to.length() or d.length() < 0.2 * to.length()):
		d = Vector3.UP - normal * normal.y # the target is behind the wall, or straight at it: up and over
	return d.normalized() if d.length() > 0.01 else _dir


## The surface it clings to now faces `n`. Going from a wall onto a ceiling, it remembers which way is out.
func _set_normal(n: Vector3) -> void:
	if n.y < -0.3 and normal.y >= -0.3:
		_out = Vector3(normal.x, 0.0, normal.z).normalized()
	elif n.y >= -0.3:
		_out = Vector3.ZERO
	normal = n


## Chews what is at `hit`: terrain or a part, but nothing at or under the waterline.
func _gnaw(hit: Dictionary) -> void:
	var at: Vector3 = hit.position
	if at.y < city.flood.level + 0.5:
		return
	var body := hit.collider as RigidBody3D
	if body:
		var part := city.bonds.part_from_hit(body, hit.shape)
		var f := city.bridge.fragment_of(part) if part else null
		if f == null:
			return
		var low := (part.get_node(^"VoxelMesh") as MeshInstance3D)
		if low and (city.bonds.get_part_transform(part) * low.get_aabb()).position.y < city.flood.level:
			return # the drowned foot of a tower: never
		f.dig_sphere(at, CHEW_RADIUS, CHEW_POWER)
	else:
		city.world.dig_sphere(at, CHEW_RADIUS, CHEW_POWER)
	_best = INF # give the new way a chance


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


## What the wind does to a clinging or swimming climber: it slides along at half a second's worth of the push.
func _drift() -> Vector3:
	return _wind * 0.5 if Engine.get_physics_frames() <= _wind_until else Vector3.ZERO


func _carry(hit: Dictionary) -> Vector3:
	var b := hit.collider as RigidBody3D
	if b == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(b.get_rid())
	return s.get_velocity_at_local_position(hit.position - b.global_position) if s else Vector3.ZERO


func _bite(dt: float) -> void:
	if target == null or mode == STUNNED or global_position.distance_to(target.global_position) > BITE_REACH:
		return
	if target is Player:
		(target as Player).hurt(BITE * dt)
	elif target is TowerCore:
		(target as TowerCore).gnaw(self, GNAW_CORE * dt)


func _wriggle_free() -> void:
	for p in get_tree().get_nodes_in_group(&"player"):
		var h := (p as Player).hand as GameHand
		if h and h.is_holding() and h.get_held() == self:
			h.let_go(&"wriggled free")
	mode = LOOSE
	_timer = 0.0


func _on_hit(other: Node) -> void:
	if mode == DEAD:
		return
	var impact := _last_v.length()
	if statue and (impact * mass >= SHATTER or (other is RigidBody3D and (other as RigidBody3D).linear_velocity.length() * (other as RigidBody3D).mass >= SHATTER)):
		_die() # frozen through, it breaks
		return
	if mode == LOOSE and impact > SLAM and city.flood.depth_at(global_position) < 0.5:
		hurt((impact - SLAM) * 5.0, &"fall")
	var b := other as RigidBody3D
	if b and b.mass >= HEAVY and not b.is_in_group(&"mutant") and (b.linear_velocity - _last_v).length() >= BLOW:
		hurt((b.linear_velocity - _last_v).length() * 2.0, &"blow")
		knock()


func _on_blast(at: Vector3, radius: float, _result: Dictionary) -> void:
	var d := global_position.distance_to(at)
	if d < radius * 1.5:
		hurt(HEALTH * (1.0 - d / (radius * 1.5)) * 1.5, &"blast")
		knock()


func _die() -> void:
	mode = DEAD
	gravity_scale = 1.0
	collision_mask = 1
	died.emit(self)
	await get_tree().create_timer(SINK_FOR).timeout
	if is_instance_valid(self):
		queue_free()
