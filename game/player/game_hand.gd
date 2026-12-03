class_name GameHand
extends UltraHand
## The hand of one player. tk_build's UltraHand, with this game's rules on top:
## - it never lifts what would move its player or the Core, however indirectly: what they stand on, what that rests on,
##   and anything welded or hinged to those; and it lets go of something that shoves such a thing along;
## - it carries the Core only while its player stands on anchored structure (the foundation, or a build pinned to the
##   world), and drops it the moment they do not;
## - it throws.

signal refused ## a grab it would not make, or a hold it let go of by these rules

@export var push_limit := 0.1 ## metres the hand may move something that holds a player or the Core up before it lets go
@export var push_forget := 0.1 ## m/s that tally fades at while nothing is being pushed
@export var jump_grace := 0.5 ## seconds the Core stays in hand while its carrier is in the air
@export var throw_speed := 14.0

var player: Player
var last_why := &"" ## why it last refused or let go
var _airborne := 0.0
var _shoved: RigidBody3D
var _shoved_from := Vector3.ZERO
var _moved := 0.0 ## metres the hand has moved such things lately
var _flash := {} ## GeometryInstance3D -> the overlay it had before the red flash
var _motion := PhysicsTestMotionParameters3D.new()
var _motion_result := PhysicsTestMotionResult3D.new()

const RED := preload("res://game/player/refused.tres")


func _ready() -> void:
	player = get_parent() as Player
	blueprints_enabled = false
	camera = player.get_node(^"Camera") # the player is ready after its children: its @onready vars are not set yet
	player.hand = self


## The city's bonds, once the player has a city (main hands it over after the scene is ready).
func _bind() -> bool:
	if bonds == null and player.city:
		bonds = player.city.bonds
	return bonds != null


func _unhandled_input(e: InputEvent) -> void:
	if not player.is_local or not player.active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e.is_action_pressed(&"hand_grab"):
		if is_holding():
			release()
		else:
			grab()
	elif e.is_action_pressed(&"hand_throw"): throw()
	elif e.is_action_pressed(&"hand_push"): adjust_distance(0.5)
	elif e.is_action_pressed(&"hand_pull"): adjust_distance(-0.5)
	elif e.is_action_pressed(&"hand_yaw_left"): rotate_held(Vector3.UP, 1)
	elif e.is_action_pressed(&"hand_yaw_right"): rotate_held(Vector3.UP, -1)
	elif e.is_action_pressed(&"hand_pitch_up"): rotate_held(Vector3.RIGHT, 1)
	elif e.is_action_pressed(&"hand_pitch_down"): rotate_held(Vector3.RIGHT, -1)
	elif e.is_action_pressed(&"hand_bond"): bond()
	elif e.is_action_pressed(&"hand_unbond"): unbond()


func grab() -> bool:
	if not _bind():
		return false
	if not super():
		_flash_aimed()
		return false
	var why := _why_not()
	if why:
		let_go(why)
		return false
	_shoved = null
	_moved = 0.0
	_airborne = 0.0
	return true


## Lets go, for `why`, and says so.
func let_go(why: StringName) -> void:
	last_why = why
	var held := body
	_flash_build(held)
	release()
	if held and held.has_meta(&"tk_unliftable"):
		held.linear_velocity = Vector3.ZERO # the Core is set down, never thrown
		held.angular_velocity = Vector3.ZERO
	refused.emit()
	if OS.is_debug_build():
		print_verbose("hand let go: ", why)


func throw() -> void:
	if not is_holding():
		return
	var held := body
	var core := held.has_meta(&"tk_unliftable")
	release()
	if not core:
		held.sleeping = false
		held.linear_velocity = -camera.global_basis.z.normalized() * throw_speed


func _physics_process(dt: float) -> void:
	if not _bind():
		return
	super(dt)
	if not is_holding() or not is_instance_valid(body):
		return
	var why := _why_not()
	if not why:
		why = _shoving(dt)
	if why:
		let_go(why)


## Why the held build may not be held, or &"" when it may.
func _why_not() -> StringName:
	var held := _held_bodies()
	var core_alone := part.has_meta(&"tk_unliftable") and bonds.get_parts(part).size() == 1
	for p: Player in get_tree().get_nodes_in_group(&"player"):
		if _holds_up(Support.chain(p, bonds), held):
			return &"under a player"
	for k: Node in get_tree().get_nodes_in_group(&"core"):
		if k is RigidBody3D and not held.has(k) and _holds_up(Support.chain(k, bonds), held):
			return &"under the Core"
	if core_alone and not immovable:
		if Support.anchored_footing(player, player.city):
			_airborne = 0.0
		elif not player.is_on_floor() and player.state == Player.WALK and _airborne < jump_grace:
			_airborne += get_physics_process_delta_time()
		else:
			return &"Core off anchored footing"
	return &""


## Moving something that holds a player or the Core up: a whack, a steady push or a slow drag alike. Counted as the
## distance the hand has moved it (its speed beyond what it had when the push began), fading while nothing is pushed,
## so touching your own raft while gluing to it never adds up.
func _shoving(dt: float) -> StringName:
	var hit := _pushed_body()
	if hit == null:
		_shoved = null
		_moved = maxf(_moved - push_forget * dt, 0.0)
		return &""
	if hit != _shoved:
		_shoved = hit
		_shoved_from = hit.linear_velocity
	_moved += (hit.linear_velocity - _shoved_from).length() * dt
	return &"shoving" if _moved > push_limit else &""


## A body the held build is pushing into from the side that holds a player or the Core up.
func _pushed_body() -> RigidBody3D:
	if body.linear_velocity.length() < 0.05:
		return null
	_motion.from = body.global_transform
	_motion.motion = body.linear_velocity * get_physics_process_delta_time() + body.linear_velocity.normalized() * 0.03
	_motion.max_collisions = 8
	if not PhysicsServer3D.body_test_motion(body.get_rid(), _motion, _motion_result):
		return null
	var chains := {}
	for p: Player in get_tree().get_nodes_in_group(&"player"):
		chains.merge(Support.chain(p, bonds))
	for k: Node in get_tree().get_nodes_in_group(&"core"):
		if k is RigidBody3D:
			chains.merge(Support.chain(k, bonds))
			chains[k] = true
	for i in _motion_result.get_collision_count():
		var other := _motion_result.get_collider(i) as RigidBody3D
		if other and chains.has(other) and absf(_motion_result.get_collision_normal(i).y) < 0.5:
			return other
	return null


func _held_bodies() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = [body] # a lone part is in no build
	for p: RigidBody3D in bonds.get_parts(part):
		var b := bonds.body_of(p)
		if b and not out.has(b):
			out.append(b)
	return out


static func _holds_up(chain: Dictionary, held: Array[RigidBody3D]) -> bool:
	return held.any(func(b: RigidBody3D) -> bool: return chain.has(b))


## The red glow on what the crosshair is on: the hand will not.
func _flash_aimed() -> void:
	var from := camera.global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * max_grab_distance))
	if not hit.is_empty() and hit.collider is RigidBody3D:
		_flash_build(hit.collider)


func _flash_build(b: RigidBody3D) -> void:
	if not is_instance_valid(b) or not is_inside_tree():
		return
	for p: RigidBody3D in bonds.get_parts(b) if bonds.get_parts(b).size() > 0 else [b]:
		for g: GeometryInstance3D in p.find_children("*", "GeometryInstance3D", true, false):
			if not _flash.has(g):
				_flash[g] = g.material_overlay
				g.material_overlay = RED
	get_tree().create_timer(0.4).timeout.connect(_unflash)


func _unflash() -> void:
	for g: GeometryInstance3D in _flash:
		if is_instance_valid(g) and g.material_overlay == RED:
			g.material_overlay = _flash[g]
	_flash.clear()
