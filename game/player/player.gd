class_name Player
extends CharacterBody3D
## One player's body: walking, mantling, climbing, swimming, and what hurts it. It moves by `intent`, which this
## machine's input fills for the local player and anything else (a test, a remote peer) may fill directly.

signal went_down(player: Player)
signal health_changed(health: float)

enum { WALK, SWIM, CLIMB, DOWN }

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const SWIM_SPEED := 3.5
const DIVE_SPEED := 2.5
const CLIMB_SPEED := 5.5
const CLIMB_SPRINT_SPEED := 7.5
const CLIMB_NORMAL_MAX_Y := 0.75
const WALL_JUMP_UP := 8.5
const WALL_JUMP_OUT := 6.0
const RELATCH_COOLDOWN := 0.2
const JUMP := 9.0
const GRAVITY := 24.0
const ACCEL := 60.0
const LOOK := 0.0025
const MANTLE := 1.5 ## the highest ledge pulled up onto from standing
const REACH := 0.8 ## how far ahead a wall is felt for
const CHEST := 1.0 ## above the feet: where walls are felt and water is deep enough to swim
const SWIM_DEPTH := 0.35 ## water this far above the chest floats the body
const BREATH := 10.0 ## seconds under water before drowning
const DROWN := 10.0 ## health a second, drowning
const SAFE_FALL := 14.0 ## m/s a landing may have and not hurt
const FALL_HURT := 8.0 ## health per m/s beyond it
const DEEP := 1.5 ## water this deep breaks a fall
const WAKE := 30.0 ## seconds down by day before waking
const WAKE_REACH := 60.0 ## metres round where it fell that footing to wake on is looked for
const WAKE_CLIMB := 3.0 ## metres above where it fell (or the flood) that footing may be: waking is no free climb
const WAKE_DEPTH := 1.5 ## metres under the flood a swimmer's middle floats: no one wakes deeper
const PICKUP_REACH := 2.0 ## metres from the chest a pickup can be taken from

@export var is_local := true ## driven by this machine's input

var city: CityWorld
var active := false ## held still while false (the city is not ready)
var state := WALK
var health := 100.0
var intent := {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}

var _under := 0.0 ## seconds the head has been under water
var _wall: Object ## what a climber hangs from
var _wall_shape := -1
var _wall_point := Vector3.ZERO
var _wall_normal := Vector3.ZERO
var _relatch_cd := 0.0
var _jump_was := false
var _mantle: Tween
var _ray := PhysicsRayQueryParameters3D.new()
var _probe := PhysicsTestMotionParameters3D.new()
var _probe_result := PhysicsTestMotionResult3D.new()

@onready var camera: Camera3D = $Camera
@onready var sprayer: SiphonSprayer = $Sprayer
var chem: ChemBody ## what is on the body: burning, wet, charged, frozen
var _blown := Vector3.ZERO ## m/s^2 something blows it at
var _blown_until := 0
var _dragged := 0.0 ## m/s something drags it under at
var _dragged_until := 0


func _ready() -> void:
	add_to_group(&"player")
	chem = ChemBody.new()
	chem.name = &"Chem"
	add_child(chem)
	camera.current = is_local
	_ray.exclude = [get_rid()]
	_ray.collision_mask = 1
	if is_local:
		_add_vignette()


func _unhandled_input(e: InputEvent) -> void:
	if not is_local:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * LOOK)
		camera.rotation.x = clampf(camera.rotation.x - e.relative.y * LOOK, -1.5, 1.5)
	# Only a click takes the mouse, never the wheel: the wheel belongs to whatever UI is up.
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and e.button_index < MOUSE_BUTTON_WHEEL_UP:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled() # the click that takes the mouse does nothing else
	elif e.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif active and state != DOWN and sprayer != null:
		if _handle_sprayer_input(e):
			get_viewport().set_input_as_handled()


## Turns body and head to look at a point.
func look_at_point(p: Vector3) -> void:
	var d := p - camera.global_position
	rotation.y = atan2(-d.x, -d.z)
	camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


## What the body stands on, hangs from or sits on; null in the air or in water.
func floor_collider() -> Object:
	return floor_contact().get("collider")


## {collider, position} of what the body stands on or hangs from; empty in the air or in water.
func floor_contact() -> Dictionary:
	if state == CLIMB:
		return {"collider": _wall, "position": _wall_point} if is_instance_valid(_wall) else {}
	if state == SWIM:
		return {}
	var best := {}
	var flattest := cos(floor_max_angle) - 0.01 # what move_and_slide itself counts as floor
	for i in get_slide_collision_count():
		var k := get_slide_collision(i)
		if k.get_normal().y > flattest:
			flattest = k.get_normal().y
			best = {"collider": k.get_collider(), "position": k.get_position()}
	if best.is_empty() and is_on_floor(): # standing still, a frame can report the floor with no collision: probe it
		_probe.from = global_transform
		_probe.motion = Vector3.DOWN * 0.1
		_probe.max_collisions = 4
		if PhysicsServer3D.body_test_motion(get_rid(), _probe, _probe_result):
			for i in _probe_result.get_collision_count():
				if _probe_result.get_collision_normal(i).y > cos(floor_max_angle) - 0.01:
					return {"collider": _probe_result.get_collider(i), "position": _probe_result.get_collision_point(i)}
	return best


func hurt(amount: float) -> void:
	if state == DOWN or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health)
	if health == 0.0:
		_go_down()


## Down: up again on the nearest dry footing.
func _go_down() -> void:
	state = DOWN
	velocity = Vector3.ZERO
	went_down.emit(self)
	await get_tree().create_timer(WAKE).timeout
	if is_inside_tree():
		wake()


## Up again, if down, at wake_spot.
func wake() -> void:
	if state != DOWN:
		return
	global_position = wake_spot(global_position)
	velocity = Vector3.ZERO
	health = 100.0
	health_changed.emit(health)
	_under = 0.0
	_relatch_cd = 0.0
	_jump_was = false
	state = WALK


## The nearest footing to `from`, within WAKE_REACH and no more than WAKE_CLIMB above it or the flood, that faces up,
## stands at least half a metre above the flood and fits the body; where it fell, no deeper than a swimmer floats, when
## there is none.
func wake_spot(from: Vector3) -> Vector3:
	var level := city.flood.level if city else -1000.0
	var space := get_world_3d().direct_space_state
	var r := 0.0
	while r <= WAKE_REACH:
		for i in 1 if r == 0.0 else 16:
			var a := TAU * i / 16.0
			_ray.from = Vector3(from.x + cos(a) * r, maxf(from.y, level) + WAKE_CLIMB, from.z + sin(a) * r)
			_ray.to = Vector3(_ray.from.x, level, _ray.from.z)
			var hit := space.intersect_ray(_ray)
			if hit.is_empty() or hit.normal.y < 0.7 or hit.position.y < level + 0.5:
				continue
			var stand := Transform3D(global_basis, hit.position + Vector3.UP * 0.05)
			if not test_move(stand, Vector3.UP * 0.1):
				return stand.origin
		r += 1.5
	return Vector3(from.x, maxf(from.y, level - WAKE_DEPTH), from.z)


func _physics_process(dt: float) -> void:
	if not active or state == DOWN:
		_jump_was = false
		return
	if is_local:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		intent = {
			"move": Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back"),
			"jump": Input.is_action_pressed(&"jump"),
			"sprint": Input.is_action_pressed(&"sprint"),
			"dive": Input.is_action_pressed(&"dive"),
			"siphon": captured and Input.is_action_pressed(&"siphon"),
			"spray": captured and Input.is_action_pressed(&"spray"),
		}
	_relatch_cd = maxf(_relatch_cd - dt, 0.0)
	_breathe(dt)
	_suffer(dt)
	if not (_mantle and _mantle.is_running()):
		if state == CLIMB:
			_climb(dt)
		else:
			var water := city.flood.depth_at(global_position + Vector3.UP * CHEST) if city else -1.0
			state = SWIM if water > SWIM_DEPTH else WALK
			if state == SWIM:
				_swim(dt)
			else:
				_walk(dt)
	if sprayer != null:
		sprayer.step(dt, bool(intent.get("siphon", false)), bool(intent.get("spray", false)))
	_jump_was = bool(intent.get("jump", false))


## Blown at `accel` (m/s^2) for this physics frame and the next: walking or swimming drifts with it.
func push(accel: Vector3) -> void:
	_blown = accel
	_blown_until = Engine.get_physics_frames() + 2


## Dragged under at `speed` m/s for this physics frame and the next: only in the water.
func drag(speed: float) -> void:
	_dragged = speed
	_dragged_until = Engine.get_physics_frames() + 2


## What the wind does to where the body is heading: half a second's worth of the push, as for a climber.
func _drift() -> Vector3:
	return _blown * 0.5 if Engine.get_physics_frames() <= _blown_until else Vector3.ZERO


## What is on the body hurts it: fire, and charge; frost slows it (in _walk).
func _suffer(dt: float) -> void:
	if chem.burning > ChemBody.WRITE:
		hurt(5.0 * dt)
	if chem.charged > ChemBody.WRITE:
		hurt(chem.charged * 8.0 * dt)


func _breathe(dt: float) -> void:
	if city and city.flood.depth_at(camera.global_position) > 0.0:
		_under += dt
		if _under > BREATH:
			hurt(DROWN * dt)
	else:
		_under = 0.0


func _wish(speed: float) -> Vector3:
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	return global_basis * Vector3(m.x, 0, m.y).limit_length() * speed


func _forward() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


func _walk(dt: float) -> void:
	var wish := _wish((SPRINT_SPEED if intent.get("sprint", false) else WALK_SPEED) * (1.0 - 0.5 * chem.frozen)) + _drift()
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * dt)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * dt)
	velocity.y -= GRAVITY * dt
	if _try_latch():
		return
	if is_on_floor() and intent.get("jump", false):
		velocity.y = JUMP
	var falling := -velocity.y
	var was_on_floor := is_on_floor()
	move_and_slide()
	if is_on_floor() and not was_on_floor and falling > SAFE_FALL:
		if not city or city.flood.depth_at(global_position) < DEEP:
			hurt((falling - SAFE_FALL) * FALL_HURT)


func _swim(dt: float) -> void:
	var wish := _wish(SWIM_SPEED) + _drift()
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * 0.5 * dt)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * 0.5 * dt)
	if intent.get("dive", false):
		velocity.y = move_toward(velocity.y, -DIVE_SPEED, ACCEL * 0.5 * dt)
	else: # float with the head above water
		var to := city.flood.level - (camera.position.y - 0.35)
		velocity.y = move_toward(velocity.y, clampf((to - global_position.y) * 3.0, -DIVE_SPEED, DIVE_SPEED), ACCEL * 0.5 * dt)
	if Engine.get_physics_frames() <= _dragged_until:
		velocity.y = -_dragged # no stroke beats the grip
	if _try_latch():
		return
	move_and_slide()


func _try_latch() -> bool:
	if _relatch_cd > 0.0:
		return false
	var pushing: bool = (intent.get("move", Vector2.ZERO) as Vector2).y < -0.5
	if not pushing:
		return false
	return (intent.get("jump", false) and _try_mantle(MANTLE)) or _try_climb()


## A wall ahead at chest height: {collider, shape, position, normal}, or empty.
func _wall_ahead(dir: Vector3, height := CHEST, reach := REACH) -> Dictionary:
	_ray.from = global_position + Vector3.UP * height
	_ray.to = _ray.from + dir * (reach + 0.35)
	return get_world_3d().direct_space_state.intersect_ray(_ray)


## Pulls up onto a ledge ahead no higher than `limit` above the feet, if there is room to stand on it.
func _try_mantle(limit: float) -> bool:
	var fwd := _forward() if state != CLIMB else -_wall_normal
	var wall := _wall_ahead(fwd, 0.4, REACH)
	if wall.is_empty() and state != CLIMB:
		return false
	_ray.from = global_position + fwd * (REACH + 0.6) + Vector3.UP * (limit + 0.3)
	_ray.to = _ray.from + Vector3.DOWN * (limit + 0.3)
	var top := get_world_3d().direct_space_state.intersect_ray(_ray)
	if top.is_empty() or top.normal.y < 0.7 or top.position.y - global_position.y < 0.3:
		return false
	var to := Transform3D(global_basis, top.position + Vector3.UP * 0.05)
	if test_move(to, Vector3.UP * 0.1):
		return false # no room to stand
	state = WALK
	velocity = Vector3.ZERO
	_mantle = create_tween()
	_mantle.tween_property(self, ^"global_position", global_position + Vector3.UP * (to.origin.y - global_position.y + 0.1), 0.2)
	_mantle.tween_property(self, ^"global_position", to.origin, 0.15)
	return true


func _try_climb() -> bool:
	var wall := _wall_ahead(_forward())
	if wall.is_empty() or absf(wall.normal.y) > CLIMB_NORMAL_MAX_Y or not city:
		return false
	if (chem != null and chem.oiled > 0.3) or Surface.is_slick(Surface.read(city, wall.collider, wall.shape, wall.position)):
		return false
	state = CLIMB
	_set_wall(wall)
	return true


func _set_wall(wall: Dictionary) -> void:
	_wall = wall.collider
	_wall_shape = wall.shape
	_wall_point = wall.position
	_wall_normal = wall.normal


func _probe_climb_wall() -> Dictionary:
	for h: float in [CHEST, CHEST - 0.35, CHEST + 0.35]:
		var hit := _wall_ahead(-_wall_normal, h, REACH + 0.3)
		if not hit.is_empty() and absf(hit.normal.y) <= CLIMB_NORMAL_MAX_Y:
			return hit
	return {}


func _climb(_dt: float) -> void:
	if intent.get("dive", false):
		_relatch_cd = RELATCH_COOLDOWN
		state = WALK
		return
	if intent.get("jump", false) and not _jump_was:
		velocity = Vector3.UP * WALL_JUMP_UP + _wall_normal * WALL_JUMP_OUT
		_relatch_cd = RELATCH_COOLDOWN
		state = WALK
		return
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	var wall := _probe_climb_wall()
	if wall.is_empty():
		if not (m.y < -0.2 and _try_mantle(CHEST + MANTLE)):
			state = WALK # over an edge with nothing to stand on, or wall dug away: drop
		return
	_set_wall(wall)
	if (chem != null and chem.oiled > 0.3) or Surface.is_slick(Surface.read(city, wall.collider, wall.shape, wall.position)):
		state = WALK # it got wet, oiled, or frosted: slip off
		return
	var wall_up := (Vector3.UP - _wall_normal * Vector3.UP.dot(_wall_normal)).normalized()
	var right := global_basis.x # the body's right, as in walking: it stays right whichever way the head is turned
	var speed := CLIMB_SPRINT_SPEED if intent.get("sprint", false) else CLIMB_SPEED
	velocity = wall_up * (-m.y) * speed + right * m.x * speed - _wall_normal * 1.5 + _carry(wall)
	move_and_slide()
	if m.y > 0.2 and is_on_floor():
		state = WALK


## The velocity of the wall where it is held: a climber rides what moves.
func _carry(wall: Dictionary) -> Vector3:
	var body := wall.collider as RigidBody3D
	if body == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(body.get_rid())
	return s.get_velocity_at_local_position(wall.position - body.global_position) if s else Vector3.ZERO


const CHAMBER_ACTIONS: Array[StringName] = [&"chamber_1", &"chamber_2", &"chamber_3"]


func _handle_sprayer_input(e: InputEvent) -> bool:
	for i in CHAMBER_ACTIONS.size():
		if e.is_action_pressed(CHAMBER_ACTIONS[i]):
			sprayer.select(i)
			return true
	if e.is_action_pressed(&"nozzle_cycle"):
		sprayer.cycle_nozzle()
		return true
	if e.is_action_pressed(&"vent"):
		sprayer.vent()
		return true
	if e.is_action_pressed(&"interact"):
		interact()
		return true
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e.is_action_pressed(&"chamber_next"):
			sprayer.select(posmod(sprayer.active + 1, sprayer.chambers.size()))
			return true
		if e.is_action_pressed(&"chamber_prev"):
			sprayer.select(posmod(sprayer.active - 1, sprayer.chambers.size()))
			return true
	return false


## Takes the nearest pickup within PICKUP_REACH, if there is one.
func interact() -> void:
	var chest := global_position + Vector3.UP * CHEST
	var best: Pickup = null
	var reach := PICKUP_REACH
	for p: Pickup in get_tree().get_nodes_in_group(&"pickup"):
		var d := chest.distance_to(p.global_position)
		if d <= reach and not p.is_queued_for_deletion():
			best = p
			reach = d
	if best:
		best.take(self)


func _add_vignette() -> void:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
uniform float hurt = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5)) * 1.41;
	COLOR = vec4(0.55, 0.0, 0.0, hurt * smoothstep(0.45, 1.0, d));
}"""
	var m := ShaderMaterial.new()
	m.shader = shader
	var rect := ColorRect.new()
	rect.material = m
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.add_child(rect)
	add_child(layer)
	health_changed.connect(func(h: float) -> void: m.set_shader_parameter(&"hurt", 1.0 - h / 100.0))
