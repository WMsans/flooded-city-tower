class_name Player
extends CharacterBody3D
## One player's body: walking, mantling, climbing, swimming, and what hurts it. It moves by `intent`, which this
## machine's input fills for the local player and anything else (a test, a remote peer) may fill directly.

signal died(player: Player)
signal health_changed(health: float)
signal dawn_healed
signal landed(material: int, drop_m: float, built: bool)
signal bounced(source: StringName)

enum { WALK, SWIM, CLIMB, DEAD }

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const SWIM_SPEED := 3.5
const FLOAT_SPEED := 2.5
const SURFACE_SPEED := 6.0 ## m/s up from more than 3 m under: a plunge returns to the surface quickly
const ENTRY_DRAG := 6.0 ## per second: how fast the water takes a plunge's speed
const EYE_HEIGHT := 1.65
const BASE_FOV := 80.0
const JUMP := 9.0
const RUBBER_JUMP := 18.3 ## apex ~7 m at GRAVITY = 24
const CHARGED_RUBBER_JUMP := 27.7 ## apex ~16 m at GRAVITY = 24
const RUBBER_RESTITUTION := 0.8
const GRAVITY := 24.0
const ACCEL := 60.0
const AIR_ACCEL := 20.0
const LOOK := 0.0025
const CHEST := 1.0 ## above the feet: where walls are felt and water is deep enough to swim
const SWIM_DEPTH := 0.20 ## water this far above the chest floats the body (below 0.30 surface equilibrium so swimming never flickers to WALK)
const MAX_HEALTH := 100.0
const DEEP := 1.5 ## water this deep breaks a fall
const NIGHT_WATER := 14.0 ## HP/s lost while swimming in harmful night water
const REMEDY := 5.0 ## HP/s a wound fades at with its remedy: wet for burns, fire for frost, rubber underfoot for shock
const ICE_REMEDY := 3.0 ## HP/s a burn fades at near ice or cold: better than nothing, worse than water
const PICKUP_REACH := 2.2 ## metres from the chest a chest/pickup can be interacted with
const CARRY_REACH := 2.6 ## metres from the camera a ToyProp can be picked up with Ctrl
const THROW_SPEED := 14.0 ## m/s along camera aim when a held toy is thrown with Spray

@export var is_local := true ## driven by this machine's input

@export var city: CityWorld
var active := false ## held still while false (the city is not ready)
var state := WALK
var wounds := Wounds.new() ## what health has been lost, by what caused it
var health: float: ## what the wounds leave; set directly, what is missing counts as fall damage
	get:
		return maxf(MAX_HEALTH - wounds.total(), 0.0)
	set(value):
		wounds.clear()
		wounds.add(Wounds.FALL, MAX_HEALTH - value)
var peak_y := 0.0 ## highest y since last on floor, wall, or water
var land_scale: Callable ## (material, falling_speed, built) -> damage multiplier; unbound means 1.0
var intent := {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}

var _probe := PhysicsTestMotionParameters3D.new()
var _probe_result := PhysicsTestMotionResult3D.new()
var climb: ClimbController
var held_toy: ToyProp = null
var _look_pitch := 0.0
var _wind_phase := 0.0
var _spray_was := false
var _throw_spray_lock := false ## suppress spray until the throw press is released
var _throw_carry_lock := false ## suppress re-grabbing until the carry key is released

@onready var camera: Camera3D = $Camera
@onready var sprayer: SiphonSprayer = $Sprayer
@onready var camera_feel: CameraFeel = get_node_or_null(^"CameraFeel") as CameraFeel
@onready var siphon_vfx: SiphonVfx = get_node_or_null(^"SiphonVfx") as SiphonVfx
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
	climb = ClimbController.new()
	climb.name = &"Climb"
	add_child(climb)
	climb.setup(self)
	_look_pitch = camera.rotation.x
	# Physics runs at 60 Hz and screens faster: every rendered frame the camera follows the interpolated body, and
	# first, so what reads the camera in _process sees this frame's.
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = -10
	_apply_camera()
	if sprayer != null:
		land_scale = sprayer.relics.land_scale
	bounced.connect(_on_bounced)


func _on_bounced(source: StringName) -> void:
	if sprayer != null:
		sprayer.relics.emit(&"on_bounce", [source])
	if camera_feel == null:
		return
	match source:
		&"rubber":
			camera_feel.add_trauma(0.18, &"rubber")
			camera_feel.add_kick(Vector3.UP * 0.8, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 2.5)
		&"charged_rubber":
			camera_feel.add_trauma(0.38, &"charged_rubber")
			camera_feel.add_kick(Vector3.UP * 1.8, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 5.0)
		&"steam":
			camera_feel.add_trauma(0.44, &"steam")
			camera_feel.add_kick(Vector3.UP * 1.6, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 4.0)
		&"blast":
			camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 3.0)


func _unhandled_input(e: InputEvent) -> void:
	if not is_local:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * LOOK)
		_look_pitch = clampf(_look_pitch - e.relative.y * LOOK, -1.5, 1.5)
		_apply_camera()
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


## Turns body and head to look at a point.
func look_at_point(p: Vector3) -> void:
	_apply_camera() # the body may have been moved since the camera was last placed
	var d := p - camera.global_position
	rotation.y = atan2(-d.x, -d.z)
	_look_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	_apply_camera()


func _process(_dt: float) -> void:
	_apply_camera(get_global_transform_interpolated().origin)


## Composes the head's base pose with CameraFeel's offsets.
func _apply_camera(feet := Vector3.INF) -> void:
	if camera == null:
		return
	var pos := camera_feel.pos_offset if camera_feel != null else Vector3.ZERO
	var rot := camera_feel.rot_offset if camera_feel != null else Vector3.ZERO
	var fov := camera_feel.fov_offset if camera_feel != null else 0.0
	# The camera is top_level: the body's current facing (so the mouse is never a tick late), at `feet`.
	var body := Transform3D(global_basis, global_position if feet == Vector3.INF else feet)
	camera.global_transform = body * Transform3D(Basis.from_euler(Vector3(_look_pitch + rot.x, rot.y, rot.z)),
			Vector3(0.0, EYE_HEIGHT, 0.0) + pos)
	camera.fov = BASE_FOV + fov


func look_pitch() -> float:
	return _look_pitch


## What the body stands on, hangs from or sits on; null in the air or in water.
func floor_collider() -> Object:
	return floor_contact().get("collider")


## {collider, position} of what the body stands on or hangs from; empty in the air or in water.
func floor_contact() -> Dictionary:
	if state == CLIMB:
		return climb.wall_contact() if climb != null else {}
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


## Health left after every wound and the weather's Frost and Scorch compound.
func effective_health() -> float:
	if exposure == null:
		return health
	return maxf(0.0, health - (exposure.cold + exposure.heat) * MAX_HEALTH)


## Dies when the compounding bar is empty.
func check_vitality() -> void:
	if state != DEAD and effective_health() <= 0.0:
		die()


## Dead, for good.
func die() -> void:
	state = DEAD
	velocity = Vector3.ZERO
	_release_held_toy(false)
	if climb != null:
		climb.reset_on_death()
	if camera_feel != null:
		camera_feel.reset()
	_apply_camera()
	died.emit(self)


## Hurt to nothing is dead, for good. `type` is the Wounds type of what did it: only falls are Wounds.FALL.
func hurt(amount: float, type: int) -> void:
	if state == DEAD or amount <= 0.0:
		return
	wounds.add(type, amount) # uncapped: a cap could round to a sliver of health and survive
	health_changed.emit(health)
	if camera_feel != null:
		if amount >= 2.0:
			camera_feel.add_trauma(clampf(0.18 + amount * 0.012, 0.22, 0.65), &"hurt", 0.85, 0.18)
			var roll_sign := 1.0 if randf() < 0.5 else -1.0
			camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3(deg_to_rad(1.2), 0.0, roll_sign * deg_to_rad(2.4)))
		else:
			camera_feel.add_trauma(0.09, &"dot", 0.16, 0.45)
	check_vitality()


## HP/s a wound of `type` fades at here and now.
func recovery_rate(type: int) -> float:
	match type:
		Wounds.BURN:
			if chem.wet > 0.3:
				return REMEDY
			if exposure.near_cold():
				return ICE_REMEDY
		Wounds.FROST:
			if exposure.near_fire():
				return REMEDY
		Wounds.SHOCK:
			if exposure.on_rubber():
				return REMEDY
	return Wounds.FADE


## Mends wounds (falls first, never flood), keeping the weather's Frost/Scorch exposure intact.
func heal(amount: float) -> void:
	if state == DEAD or amount <= 0.0 or wounds.healable() <= 0.0:
		return
	wounds.heal(amount)
	health_changed.emit(health)


## Restores full health and clears exposure to a living player.
func heal_full() -> void:
	if state == DEAD:
		return
	var was_hurt := health < MAX_HEALTH
	var was_exposed := exposure != null and (exposure.cold > 0.0 or exposure.heat > 0.0)
	wounds.clear()
	if exposure != null:
		exposure.clear()
	health_changed.emit(health)
	if was_hurt or was_exposed:
		dawn_healed.emit()


func _physics_process(dt: float) -> void:
	_apply_camera() # game logic aims from where the body is, not from the last frame drawn
	if not active or state == DEAD:
		_release_held_toy(false)
		_throw_spray_lock = false
		_throw_carry_lock = false
		_spray_was = false
		peak_y = global_position.y
		if climb != null:
			climb.clear_prompts()
		if camera_feel != null:
			camera_feel.reset()
		_apply_camera()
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
	if climb != null:
		climb.begin_frame(dt, intent)
	_suffer(dt)
	if state == DEAD:
		return # burned or shocked just now: nothing left to swim, walk or spray
	var water_chest := city.flood.depth_at(global_position + Vector3.UP * CHEST) if city and city.flood else -1.0
	if city and city.flood and city.flood.harmful and water_chest > SWIM_DEPTH:
		hurt(NIGHT_WATER * dt, Wounds.FLOOD)
		if state == DEAD:
			return
	wounds.step(dt, recovery_rate) # no health_changed: the HUD polls, and a beat every frame would jitter the bar
	if climb != null and climb.is_mantling():
		peak_y = global_position.y
		climb.step_mantle(dt, intent)
	elif state == CLIMB:
		var water_head := city.flood.depth_at(global_position + Vector3.UP * (EYE_HEIGHT - 0.15)) if city and city.flood else -1.0
		climb.step_climb(dt, intent, _active_wind(), water_chest, water_head)
	else:
		state = SWIM if water_chest > SWIM_DEPTH else WALK
		if state == SWIM:
			_swim(dt)
		else:
			_walk(dt)
	var dive_held := bool(intent.get("dive", false))
	var spray_held := bool(intent.get("spray", false))
	var throw_pressed := spray_held and not _spray_was
	if not dive_held:
		_throw_carry_lock = false
	if not spray_held:
		_throw_spray_lock = false
	var mantling := climb != null and climb.is_mantling()
	if state == WALK and not mantling:
		if held_toy != null:
			if not is_instance_valid(held_toy) or held_toy.depleted:
				_release_held_toy(false)
			elif throw_pressed:
				throw_held_toy()
				_throw_spray_lock = true
				_throw_carry_lock = true
			elif not dive_held:
				_release_held_toy(true)
			elif get_world_3d() == null or not held_toy.step_hold(dt, camera, get_world_3d().direct_space_state):
				_release_held_toy(false)
		elif dive_held and not _throw_carry_lock:
			var pick := nearest_carryable_toy()
			if pick != null:
				held_toy = pick
				held_toy.begin_hold(self)
	elif held_toy != null:
		_release_held_toy(false)
	if state != DEAD and camera_feel != null:
		var wind := _active_wind()
		var wind_len := wind.length()
		if wind_len > 4.0:
			_wind_phase += dt
			var w := clampf((wind_len - 4.0) / 14.0, 0.0, 1.0)
			camera_feel.set_channel(&"wind_buffet", Vector3(sin(_wind_phase * 2.7) * 0.012 * w, cos(_wind_phase * 2.1) * 0.008 * w, 0.0), Vector3(0.0, 0.0, sin(_wind_phase * 2.3) * deg_to_rad(0.65) * w))
		else:
			camera_feel.clear_channel(&"wind_buffet")
		camera_feel.step(dt)
	_apply_camera()
	if sprayer != null and state != DEAD: # a landing may have killed
		var free := state != CLIMB and not (climb != null and climb.is_mantling()) and held_toy == null # both hands are on the wall or carrying a toy
		sprayer.step(dt, free and bool(intent.get("siphon", false)), free and spray_held and not _throw_spray_lock)
	if climb != null and state != DEAD:
		climb.update_prompts(dt, intent, _look_pitch, state == SWIM)
	_spray_was = spray_held


## Blown at `accel` (m/s^2) for this physics frame and the next: walking or swimming drifts with it.
func push(accel: Vector3) -> void:
	_blown = accel
	_blown_until = Engine.get_physics_frames() + 2


## Dragged under at `speed` m/s for this physics frame and the next: only in the water.
func drag(speed: float) -> void:
	_dragged = speed
	_dragged_until = Engine.get_physics_frames() + 2


## What the wind does to where the body is heading: half a second's worth of the push.
func _drift() -> Vector3:
	return _blown * 0.5 if Engine.get_physics_frames() <= _blown_until else Vector3.ZERO


## The current wind push when it is active, for a climber holding on.
func _active_wind() -> Vector3:
	return _blown if Engine.get_physics_frames() <= _blown_until else Vector3.ZERO


## What is on the body hurts it: fire, and charge; frost slows it (in _walk).
func _suffer(dt: float) -> void:
	if chem.burning > ChemBody.WRITE:
		hurt(5.0 * dt, Wounds.BURN)
	if chem.charged > ChemBody.WRITE:
		hurt(chem.charged * 8.0 * dt, Wounds.SHOCK)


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
	if climb != null and climb.try_wall(intent, _look_pitch, false):
		return
	if was_on_floor and intent.get("jump", false):
		var under := floor_contact()
		var hit_pos: Vector3 = under.get("position", global_position)
		var under_col: Object = under.get("collider")
		if under_col is RubberBumperToy:
			var pad := under_col as RubberBumperToy
			if pad.is_charged():
				velocity = pad.global_basis.y.normalized() * CHARGED_RUBBER_JUMP
				peak_y = global_position.y
				bounced.emit(&"charged_rubber")
			else:
				velocity.y = maxf(velocity.y, RUBBER_JUMP)
				peak_y = global_position.y
				bounced.emit(&"rubber")
		else:
			var floor_mat: int = Surface.read(city, under_col, -1, hit_pos).material if city and not under.is_empty() else -1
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
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	var pushed_toys := {}
	for i in get_slide_collision_count():
		var col_info := get_slide_collision(i)
		var collider := col_info.get_collider()
		if collider is ToyProp:
			var toy := collider as ToyProp
			if pushed_toys.has(toy):
				continue
			if toy != held_toy and is_instance_valid(toy) and not toy.depleted and not toy.freeze and absf(col_info.get_normal().y) < 0.55:
				var n := col_info.get_normal()
				var horiz_n := Vector3(n.x, 0.0, n.z)
				if horiz_n.length_squared() > 0.0001:
					horiz_n = horiz_n.normalized()
					pushed_toys[toy] = true
					toy.sleeping = false
					toy.apply_central_impulse(-horiz_n * minf(horiz_speed * 2.2, 18.0) * dt * toy.mass)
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
				hurt(float(info.damage) * mult, Wounds.FALL)
			if drop >= 1.5 and state != DEAD and camera_feel != null:
				var t := clampf((drop - 1.5) / 10.5, 0.0, 1.0)
				var cushion := 0.45 if (mat == Mat.FOAM or mat == Mat.RUBBER) else 1.0
				camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0,
					Vector3(0.0, -lerpf(0.035, 0.15, t) * cushion, 0.0),
					Vector3(-deg_to_rad(lerpf(0.4, 1.6, t)) * cushion, 0.0, 0.0))
				camera_feel.add_trauma(lerpf(0.10, 0.55, t) * cushion, &"land")
			landed.emit(mat, drop, built)
	if is_on_floor():
		peak_y = global_position.y
	if state == WALK and not is_on_floor() and sprayer != null:
		sprayer.relics.emit(&"on_air_tick", [dt])


func _swim(dt: float) -> void:
	peak_y = global_position.y
	var wish := _wish(SWIM_SPEED) + _drift()
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * 0.5 * dt)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * 0.5 * dt)
	if velocity.y < -FLOAT_SPEED:
		velocity.y *= exp(-ENTRY_DRAG * dt) # the water stops a plunge, however high it came from
	# Float with the head above water: from deep, quicker.
	var under := city.flood.level - (EYE_HEIGHT - 0.35) - global_position.y
	var up := SURFACE_SPEED if under > 3.0 else FLOAT_SPEED
	velocity.y = move_toward(velocity.y, clampf(under * 3.0, -FLOAT_SPEED, up), ACCEL * 0.5 * dt)
	if Engine.get_physics_frames() <= _dragged_until:
		velocity.y = -_dragged # no stroke beats the drag
	if climb != null and climb.try_wall(intent, _look_pitch, true):
		return
	move_and_slide()


## Knocked off the wall by a blast, a geyser or debris. Call before changing `velocity`: a climb overwrites it.
func release_climb() -> void:
	if climb != null:
		climb.release()


func _handle_sprayer_input(e: InputEvent) -> bool:
	if e.is_action_pressed(&"interact"):
		interact()
		return true
	return false


## Nearest interactable chest/pickup within PICKUP_REACH with unobstructed Layer-1 LOS, or null.
func nearest_interactable() -> Pickup:
	if not active or state == DEAD or not is_inside_tree():
		return null
	var chest := global_position + Vector3.UP * CHEST
	var w3d := get_world_3d()
	var space: PhysicsDirectSpaceState3D = w3d.direct_space_state if w3d != null else null
	var from := camera.global_position if camera != null else chest
	var best: Pickup = null
	var reach := PICKUP_REACH
	for p: Pickup in get_tree().get_nodes_in_group(&"pickup"):
		if p.is_queued_for_deletion() or not p.can_interact():
			continue
		var target := p.global_position + Vector3.UP * 0.45
		var d := chest.distance_to(target)
		if d > reach:
			continue
		if space != null:
			var excl: Array[RID] = [get_rid()]
			var solid := p.get_node_or_null(^"Pose/SolidBody") as StaticBody3D
			if solid != null:
				excl.append(solid.get_rid())
			var q := PhysicsRayQueryParameters3D.create(from, target, 1)
			q.exclude = excl
			if not space.intersect_ray(q).is_empty():
				continue
		best = p
		reach = d
	return best


## Opens or claims the nearest interactable chest/pickup within PICKUP_REACH, if there is one.
func interact() -> void:
	var best := nearest_interactable()
	if best != null:
		best.interact(self)


## Nearest carryable ToyProp along camera aim within CARRY_REACH, occluded by closer Layer-1 terrain.
func nearest_carryable_toy() -> ToyProp:
	if camera == null or not is_inside_tree():
		return null
	var w3d := get_world_3d()
	if w3d == null:
		return null
	var space := w3d.direct_space_state
	var from := camera.global_position
	var to := from - camera.global_basis.z * CARRY_REACH
	var excl: Array[RID] = [get_rid()]
	var toy_q := PhysicsRayQueryParameters3D.create(from, to, ToyProp.BODY_LAYER)
	toy_q.exclude = excl
	var toy_hit := space.intersect_ray(toy_q)
	if toy_hit.is_empty():
		return null
	var col: Object = toy_hit.collider
	if not (col is ToyProp):
		return null
	var prop := col as ToyProp
	if prop.depleted or prop.proxy_mode or not prop.carryable:
		return null
	var terr_q := PhysicsRayQueryParameters3D.create(from, to, 1)
	terr_q.exclude = excl
	var terr_hit := space.intersect_ray(terr_q)
	if not terr_hit.is_empty() and from.distance_to(terr_hit.position as Vector3) < from.distance_to(toy_hit.position as Vector3):
		return null
	return prop


## Whether the player can start holding a toy under the crosshair right now.
func can_hold_toy() -> bool:
	return active and state == WALK and not (climb != null and climb.is_mantling()) and (held_toy == null or not is_instance_valid(held_toy)) and nearest_carryable_toy() != null


## Throws the carried toy along camera aim, adding the player's current velocity.
func throw_held_toy(speed := THROW_SPEED) -> bool:
	if held_toy == null or not is_instance_valid(held_toy) or camera == null:
		return false
	var toy := held_toy
	held_toy = null
	var aim := -camera.global_basis.z.normalized()
	toy.end_hold(velocity + aim * speed)
	if camera_feel != null:
		camera_feel.add_trauma(0.06, &"throw", 0.25, 0.1)
		camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3(deg_to_rad(-0.8), 0.0, 0.0))
	return true


## Clears the held toy if it matches `toy` (used by ToyProp._deplete()).
func release_held_toy_if(toy: ToyProp) -> void:
	if held_toy == toy:
		_release_held_toy(false)


func _release_held_toy(gentle_nudge := true) -> void:
	if held_toy != null and is_instance_valid(held_toy):
		held_toy.end_hold(velocity + (_forward() * 1.2 if gentle_nudge else Vector3.ZERO))
	held_toy = null
