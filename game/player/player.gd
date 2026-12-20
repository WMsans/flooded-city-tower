class_name Player
extends CharacterBody3D
## One player's body: walking, mantling, climbing, swimming, and what hurts it. It moves by `intent`, which this
## machine's input fills for the local player and anything else (a test, a remote peer) may fill directly.

signal died(player: Player)
signal health_changed(health: float)
signal landed(material: int, drop_m: float, built: bool)
signal bounced(source: StringName)

enum { WALK, SWIM, CLIMB, DEAD }

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const SWIM_SPEED := 3.5
const FLOAT_SPEED := 2.5
const SURFACE_SPEED := 6.0 ## m/s up from more than 3 m under: a plunge returns to the surface quickly
const ENTRY_DRAG := 6.0 ## per second: how fast the water takes a plunge's speed
const CLIMB_SPEED := 4.5
const CLIMB_SPRINT_SPEED := 6.5
const GRIP := 7.0 ## vertical metres climbed before dropping
const SPRINT_DRAIN := 1.5 ## grip drain multiplier while sprinting
const GRIP_DELAY := 0.25 ## seconds on steady flat floor before grip refills
const GRIP_REFILL := 1.5 ## seconds to refill grip from zero to full
const OVERHANG_Y := -0.1 ## wall normal y below this is an overhang
const CLIMB_NORMAL_MAX_Y := 0.75
const WALL_JUMP_UP := 8.5
const WALL_JUMP_OUT := 6.0
const RELATCH_COOLDOWN := 0.2
const JUMP := 9.0
const RUBBER_JUMP := 18.3 ## apex ~7 m at GRAVITY = 24
const CHARGED_RUBBER_JUMP := 27.7 ## apex ~16 m at GRAVITY = 24
const RUBBER_RESTITUTION := 0.8
const GRAVITY := 24.0
const ACCEL := 60.0
const AIR_ACCEL := 20.0
const LOOK := 0.0025
const MANTLE := 1.5 ## the highest ledge pulled up onto from standing
const REACH := 0.8 ## how far ahead a wall is felt for
const CHEST := 1.0 ## above the feet: where walls are felt and water is deep enough to swim
const SWIM_DEPTH := 0.20 ## water this far above the chest floats the body (below 0.30 surface equilibrium so swimming never flickers to WALK)
const MAX_HEALTH := 100.0
const DEEP := 1.5 ## water this deep breaks a fall
const NIGHT_WATER := 14.0 ## HP/s lost while swimming in harmful night water
const PICKUP_REACH := 2.0 ## metres from the chest a pickup can be taken from

@export var is_local := true ## driven by this machine's input

var city: CityWorld
var active := false ## held still while false (the city is not ready)
var state := WALK
var health := MAX_HEALTH
var grip := GRIP
var peak_y := 0.0 ## highest y since last on floor, wall, or water
var land_scale: Callable ## (material, falling_speed, built) -> damage multiplier; unbound means 1.0
var intent := {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}

var _floor_time := 0.0 ## seconds spent continuously on a steady flat floor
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
var exposure: Exposure ## Cold Snap and Heatwave meters
var _blown := Vector3.ZERO ## m/s^2 something blows it at
var _blown_until := 0
var _dragged := 0.0 ## m/s something drags it under at
var _dragged_until := 0


func _ready() -> void:
	add_to_group(&"player")
	peak_y = global_position.y
	chem = ChemBody.new()
	chem.name = &"Chem"
	add_child(chem)
	exposure = Exposure.new()
	exposure.name = &"Exposure"
	add_child(exposure)
	camera.current = is_local
	_ray.exclude = [get_rid()]
	_ray.collision_mask = 1
	if sprayer != null:
		land_scale = sprayer.relics.land_scale
	bounced.connect(_on_bounced)


func _on_bounced(source: StringName) -> void:
	if sprayer != null:
		sprayer.relics.emit(&"on_bounce", [source])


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
	elif active and state != DEAD and sprayer != null:
		if _handle_sprayer_input(e):
			get_viewport().set_input_as_handled()


## Whether the hands are free to siphon or spray.
func hands_free() -> bool:
	return state != CLIMB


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


## Hurt to nothing is dead, for good.
func hurt(amount: float) -> void:
	if state == DEAD or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health)
	if health == 0.0:
		state = DEAD
		velocity = Vector3.ZERO
		if _mantle:
			_mantle.kill() # a pull-up half done would carry the body on
		died.emit(self)


## Restores full health to a living player.
func heal_full() -> void:
	if state == DEAD:
		return
	health = MAX_HEALTH
	health_changed.emit(health)


func _physics_process(dt: float) -> void:
	if not active or state == DEAD:
		_jump_was = false
		_floor_time = 0.0
		peak_y = global_position.y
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
	_suffer(dt)
	if state == DEAD:
		return # burned or shocked just now: nothing left to swim, walk or spray
	if _mantle and _mantle.is_running():
		peak_y = global_position.y
		_floor_time = 0.0
	else:
		if state == CLIMB:
			_climb(dt)
		else:
			var water := city.flood.depth_at(global_position + Vector3.UP * CHEST) if city else -1.0
			state = SWIM if water > SWIM_DEPTH else WALK
			if state == SWIM:
				_swim(dt)
			else:
				_walk(dt)
		_refill_grip(dt)
	if sprayer != null and state != DEAD: # a landing may have killed
		var free := hands_free()
		sprayer.step(dt, free and bool(intent.get("siphon", false)), free and bool(intent.get("spray", false)))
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


func _wish(speed: float) -> Vector3:
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	return global_basis * Vector3(m.x, 0, m.y).limit_length() * speed


func _forward() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


func _walk(dt: float) -> void:
	var was_on_floor := is_on_floor()
	if was_on_floor:
		peak_y = global_position.y
	else:
		peak_y = maxf(peak_y, global_position.y)
	var wish := _wish((SPRINT_SPEED if intent.get("sprint", false) else WALK_SPEED) * (1.0 - 0.5 * chem.frozen)) + _drift()
	var horiz_wish := Vector2(wish.x, wish.z)
	if was_on_floor:
		velocity.x = move_toward(velocity.x, wish.x, ACCEL * dt)
		velocity.z = move_toward(velocity.z, wish.z, ACCEL * dt)
	elif horiz_wish.length_squared() > 0.0001:
		var wspeed := horiz_wish.length()
		var wdir := horiz_wish / wspeed
		var proj := Vector2(velocity.x, velocity.z).dot(wdir)
		var add := clampf(wspeed - proj, 0.0, AIR_ACCEL * dt)
		velocity.x += wdir.x * add
		velocity.z += wdir.y * add
	velocity.y -= GRAVITY * dt
	if _try_latch():
		return
	if was_on_floor and intent.get("jump", false):
		var under := floor_contact()
		var hit_pos: Vector3 = under.get("position", global_position)
		var floor_mat: int = Surface.read(city, under.get("collider"), -1, hit_pos).material if city and not under.is_empty() else -1
		if floor_mat == Mat.RUBBER:
			if city and city.charged_rubber and city.charged_rubber.is_charged(hit_pos):
				var normal := get_floor_normal()
				if normal.length_squared() < 0.01:
					normal = Vector3.UP
				velocity = normal.normalized() * CHARGED_RUBBER_JUMP
				peak_y = global_position.y
				bounced.emit(&"charged_rubber")
			else:
				velocity.y = maxf(velocity.y, RUBBER_JUMP)
				peak_y = global_position.y
				bounced.emit(&"rubber")
		else:
			velocity.y = maxf(velocity.y, JUMP)
	var falling := -velocity.y
	move_and_slide()
	if city and is_on_floor() and not was_on_floor:
		var drop := maxf(peak_y - global_position.y, 0.0)
		if drop > 0.05:
			var under := floor_contact()
			var info := Fall.landing(city, under.get("collider"), under.get("position", global_position), drop)
			var mat := int(info.material)
			var built := bool(info.built)
			if mat == Mat.RUBBER:
				var bounce := falling * RUBBER_RESTITUTION
				if bounce > 2.0:
					velocity.y = bounce
			else:
				var mult := float(land_scale.call(mat, falling, built)) if land_scale.is_valid() else 1.0
				hurt(float(info.damage) * mult)
			landed.emit(mat, drop, built)
	if is_on_floor():
		peak_y = global_position.y
	if state == WALK and not is_on_floor() and sprayer != null and not (_mantle and _mantle.is_running()):
		sprayer.relics.emit(&"on_air_tick", [dt])


func _swim(dt: float) -> void:
	if city and city.flood and city.flood.harmful:
		hurt(NIGHT_WATER * dt)
		if state == DEAD:
			return
	peak_y = global_position.y
	var wish := _wish(SWIM_SPEED) + _drift()
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * 0.5 * dt)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * 0.5 * dt)
	if velocity.y < -FLOAT_SPEED:
		velocity.y *= exp(-ENTRY_DRAG * dt) # the water stops a plunge, however high it came from
	# Float with the head above water: from deep, quicker.
	var under := city.flood.level - (camera.position.y - 0.35) - global_position.y
	var up := SURFACE_SPEED if under > 3.0 else FLOAT_SPEED
	velocity.y = move_toward(velocity.y, clampf(under * 3.0, -FLOAT_SPEED, up), ACCEL * 0.5 * dt)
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
	peak_y = global_position.y
	_mantle = create_tween()
	_mantle.tween_property(self, ^"global_position", global_position + Vector3.UP * (to.origin.y - global_position.y + 0.1), 0.2)
	_mantle.tween_property(self, ^"global_position", to.origin, 0.15)
	return true


func _climbable_normal(n: Vector3) -> bool:
	return n.y >= OVERHANG_Y and n.y <= CLIMB_NORMAL_MAX_Y


func _refill_grip(dt: float) -> void:
	if state == WALK and is_on_floor() and get_floor_normal().y > 0.7:
		_floor_time += dt
		if _floor_time > GRIP_DELAY:
			var active_dt := minf(dt, _floor_time - GRIP_DELAY)
			grip = minf(grip + (GRIP / GRIP_REFILL) * active_dt, GRIP)
	else:
		_floor_time = 0.0


func _try_climb() -> bool:
	if grip <= 0.0:
		return false
	var wall := _wall_ahead(_forward())
	if wall.is_empty() or not _climbable_normal(wall.normal) or not city:
		return false
	if (chem != null and chem.oiled > 0.3) or Surface.is_slick(Surface.read(city, wall.collider, wall.shape, wall.position)):
		return false
	state = CLIMB
	peak_y = global_position.y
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
		if not hit.is_empty() and _climbable_normal(hit.normal):
			return hit
	return {}


func _climb(_dt: float) -> void:
	peak_y = global_position.y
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
			velocity.y = minf(velocity.y, 0.0)
		return
	_set_wall(wall)
	if (chem != null and chem.oiled > 0.3) or Surface.is_slick(Surface.read(city, wall.collider, wall.shape, wall.position)):
		_relatch_cd = RELATCH_COOLDOWN
		state = WALK # it got wet, oiled, or frosted: slip off
		velocity.y = minf(velocity.y, 0.0)
		return
	var sprinting := bool(intent.get("sprint", false))
	var wall_up := (Vector3.UP - _wall_normal * Vector3.UP.dot(_wall_normal)).normalized()
	var right := global_basis.x # the body's right, as in walking: it stays right whichever way the head is turned
	var speed := CLIMB_SPRINT_SPEED if sprinting else CLIMB_SPEED
	velocity = wall_up * (-m.y) * speed + right * m.x * speed - _wall_normal * 1.5 + _carry(wall)
	var y0 := global_position.y
	move_and_slide()
	peak_y = global_position.y
	var climbed := maxf(global_position.y - y0, 0.0)
	if climbed > 0.0:
		grip = maxf(grip - climbed * (SPRINT_DRAIN if sprinting else 1.0), 0.0)
	if grip <= 0.0:
		grip = 0.0
		_relatch_cd = RELATCH_COOLDOWN
		state = WALK
		velocity.y = minf(velocity.y, 0.0)
		return
	if m.y > 0.2 and is_on_floor():
		state = WALK


## Releases a climbing player back to walking with a relatch cooldown.
func release_climb() -> void:
	if state == CLIMB:
		state = WALK
		peak_y = global_position.y
		_relatch_cd = RELATCH_COOLDOWN


## The velocity of the wall where it is held: a climber rides what moves.
func _carry(wall: Dictionary) -> Vector3:
	var body := wall.collider as RigidBody3D
	if body == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(body.get_rid())
	return s.get_velocity_at_local_position(wall.position - body.global_position) if s else Vector3.ZERO


func _handle_sprayer_input(e: InputEvent) -> bool:
	if e.is_action_pressed(&"interact"):
		interact()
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
