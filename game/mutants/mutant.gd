class_name Mutant
extends RigidBody3D
## What every mutant is: a rigid body, so blasts and falling slabs all move it, with the states of a body, that hunts
## the nearest player it can see and bites what nothing shields, can be hurt, stunned, knocked and blown, and pays fuel
## when it dies. How it gets about is its kind's (_move).

signal died(mutant: Mutant)

enum { SWIM, CRAWL, LOOSE, STUNNED, DEAD }

const HEALTH := 30.0
const BITE := 10.0 ## damage a second to a player, within BITE_REACH
const BITE_REACH := 1.3
const BLOW := 5.0 ## m/s of a heavy body striking it that hurts
const HEAVY := 80.0 ## kg a body must weigh to hurt by striking
const STUN := 3.0
const SINK_FOR := 5.0 ## seconds a dead one takes to go
const BURN := 12.0 ## damage a second on fire, once dry
const SHATTER := 200.0 ## N*s of a blow that breaks a frozen one
const SHOCK := 10.0 ## damage of each stun by charge: a charged floor kills a wet one in three
const FLEE_FOR := 15.0 ## seconds a retreating one has to reach the water before it simply goes
const KNOCKED := 0.4 ## seconds a blow, a blast or a throw keeps it loose: the impulse lands on the next physics step
const DROPS := 3 ## floating fuel shards a dead one leaves
const ANCHOR_FROM := 35.0 ## metres from every player past which it carries its own collision: theirs ends at 40

@export var city: CityWorld
@export var idle := false ## seeks nothing: it clings, falls, swims and fights as ever, but stays where it is

var mode := LOOSE
var health := HEALTH
var target: Node3D
var chem: ChemBody ## its burning, wet, charged and frozen; they come out of the flood wet
var wet: bool: ## wet enough to carry charge and to need drying before it burns
	get:
		return chem != null and chem.wet > ChemBody.WRITE
	set(v):
		if chem:
			chem.wet = 1.0 if v else 0.0
var statue := false ## frozen through: it stands still, and a blow breaks it
var fleeing := false

var _timer := 0.0
var _retarget := 0.0
var _last_v := Vector3.ZERO
var _loose := 0.0 ## seconds it must stay loose
var _wind := Vector3.ZERO ## m/s^2 something blows it at
var _wind_until := 0
var _flee := 0.0
var _anchor: VoxelViewer ## the city solid round it, where no player is near enough to make it so


func _ready() -> void:
	add_to_group(&"mutant")
	collision_layer = 4
	collision_mask = 1 # not each other: a crowd that knocks itself off a wall never reaches anything, and costs more
	mass = 80.0
	lock_rotation = true
	continuous_cd = false # costly over dense terrain, and a mutant is slow except when thrown
	var slip := PhysicsMaterial.new() # it moves itself every frame: friction would only pin it to what it presses on
	slip.friction = 0.0
	physics_material_override = slip
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_hit)
	chem = ChemBody.new()
	chem.name = &"Chem"
	chem.city = city
	add_child(chem)
	chem.wet = 1.0
	if city:
		city.world.exploded.connect(_on_blast)
	_anchor = VoxelViewer.new()
	_anchor.name = &"Anchor"
	_anchor.view_distance = 8.0
	_anchor.vertical_view_distance = 8.0
	_anchor.collision_distance = 6.0
	_anchor.chemistry_distance = 0.0
	_anchor.enabled = false
	add_child(_anchor)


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


## Blown at `accel` (m/s^2) for this physics frame and the next: one holding on drifts with it, a loose one flies.
func push(accel: Vector3) -> void:
	_wind = accel
	_wind_until = Engine.get_physics_frames() + 2


## Knocked off whatever it held, for at least KNOCKED seconds.
func knock() -> void:
	if mode != DEAD:
		mode = LOOSE if not statue else STUNNED
		_loose = KNOCKED


## Whether it is inside something solid (it should never be).
func inside_geometry() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var node := get_node(^"Shape") as CollisionShape3D
	var shape := node.shape.duplicate() as CapsuleShape3D
	shape.radius *= 0.6
	shape.height *= 0.6
	q.shape = shape
	q.transform = node.global_transform
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _physics_process(dt: float) -> void:
	if mode == DEAD:
		return
	_loose -= dt
	_retarget -= dt
	if not is_instance_valid(target):
		target = null
	if _retarget <= 0.0:
		_retarget = 0.5
		target = null if idle else (_away() if fleeing else _hunt())
		_anchor.enabled = _far()
	if fleeing:
		_flee += dt
		if mode == SWIM or _flee > FLEE_FOR:
			queue_free()
			return
	_suffer(dt)
	if statue:
		_last_v = linear_velocity # for the blow that breaks it
		return
	if mode == STUNNED:
		gravity_scale = 1.0
		_timer -= dt
		if _timer <= 0.0:
			mode = LOOSE
	_move(dt)
	if mode == LOOSE and Engine.get_physics_frames() <= _wind_until:
		linear_velocity += _wind * dt
	_bite(dt)
	_last_v = linear_velocity


## How its kind gets about, each physics frame it is not a statue.
func _move(_dt: float) -> void:
	pass


## Whether it is more than ANCHOR_FROM from every player.
func _far() -> bool:
	for p in get_tree().get_nodes_in_group(&"player"):
		if global_position.distance_to((p as Node3D).global_position) <= ANCHOR_FROM:
			return false
	return true


## What it goes for.
func _hunt() -> Node3D:
	return _nearest()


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


## Somewhere out in the flood, away from the city's middle: where a retreating one heads.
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


## The players it can see who are alive.
func _in_sight() -> Array[Player]:
	var out: Array[Player] = []
	for n in get_tree().get_nodes_in_group(&"player"):
		var t := n as Player
		if t and t.state != Player.DEAD and not Sight.blocked(global_position + Vector3.UP * 0.5, t.global_position + Vector3.UP):
			out.append(t)
	return out


func _nearest() -> Node3D:
	var best: Node3D = null
	var d := INF
	for t in _in_sight():
		var e := global_position.distance_to(t.global_position)
		if e < d:
			d = e
			best = t
	return best


## What the wind does to one holding on or swimming: it slides along at half a second's worth of the push.
func _drift() -> Vector3:
	return _wind * 0.5 if Engine.get_physics_frames() <= _wind_until else Vector3.ZERO


func _bite(dt: float) -> void:
	if target == null or mode == STUNNED or global_position.distance_to(target.global_position) > BITE_REACH:
		return
	if target is Player and _reaches(target as Player):
		(target as Player).hurt(BITE * dt)


## Whether nothing stands between its jaws and the nearest of `p`'s height: not a deck underfoot, nor a sprayed wall.
func _reaches(p: Player) -> bool:
	var at := p.global_position
	at.y = clampf(global_position.y, at.y + 0.35, at.y + 1.45)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, at, 1)).is_empty()


func _on_hit(other: Node) -> void:
	if mode == DEAD:
		return
	var impact := _last_v.length()
	if statue and (impact * mass >= SHATTER or (other is RigidBody3D and (other as RigidBody3D).linear_velocity.length() * (other as RigidBody3D).mass >= SHATTER)):
		_die() # frozen through, it breaks
		return
	if mode == LOOSE and impact > Fall.SAFE[-1]:
		var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + _last_v.normalized() * 1.5, 1, [get_rid()])
		var at := get_world_3d().direct_space_state.intersect_ray(ray) # where it struck: its middle is well off it
		hurt(Fall.landing(city, at.get("collider", other), at.get("position", global_position), impact), &"fall")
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
	_anchor.enabled = false
	died.emit(self)
	_drop.call_deferred() # a death can come out of a contact, where no body may be added
	get_tree().create_timer(SINK_FOR).timeout.connect(queue_free) # no await: one freed first takes the connection with it


## Kills pay: it bursts into floating fuel.
func _drop() -> void:
	if city == null:
		return
	for i in DROPS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / DROPS)
		city.debris.spawn_piece(global_position + way * 0.4, Mat.FUEL, way + Vector3.UP * 2.0)
