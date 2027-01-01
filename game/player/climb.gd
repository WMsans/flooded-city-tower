class_name ClimbController
extends Node
## Surface-anchor climbing inspired by PEAK + BotW: anchor-based progressive spherecast wall sampling,
## seamless convex/concave wrapping, ceiling-aware ledge mantling, directional lunges, clutch saves,
## continuous surface slip, and first-person camera feel.

const CLIMB_SPEED := 2.2
const CLIMB_DOWN_SPEED := 6.6 ## PEAK-style 3x climb speed fast slide-down
const CLIMB_ACCEL := 18.0
const STANDOFF := 0.45
const CHEST := 1.0
const REACH_EYE := 1.35
const REACH_CHEST := 1.45
const REACH_KNEE := 1.15
const KNEE := 0.55
const NORMAL_SMOOTH := 14.0
const OVERHANG_MIN_Y := -0.70 ## ~134 deg overhang allowed so rough voxel protrusions never detach you

const ANCHOR_RAY_OUT := 0.42 ## PEAK RaycastPos(): start probes outside the current surface face
const SAMPLE_FRONT := 0.50 ## PEAK frontTarget: catches concave inner corners and protruding bumps
const SAMPLE_BACK := 1.00 ## PEAK backTarget: wraps around convex corners and over top ledges
const SAMPLE_RADII: Array[float] = [0.0, 0.10, 0.20, 0.30, 0.40]
const GRAB_RADII: Array[float] = [0.0, 0.06, 0.14]
const SUBSTEP_MAX := 0.18
const LOST_WALL_GRACE := 0.12
const CEIL_LUNGE_MIN_Y := -0.40 ## Steep overhead faces that clamp upward lunge bursts before outward slide-off

const MANTLE_MAX := 1.65
const MANTLE_MIN_GROUND := 0.25
const MANTLE_MIN_CLIMB := -0.35
const LEDGE_LOOKS: Array[float] = [0.45, 0.75, 1.05, 1.35]
const MANTLE_INWARD_OFFSETS: Array[float] = [0.35, 0.18, 0.55, 0.0]
const MANTLE_CARRY_SPEED := 2.5
const MANTLE_STUCK_LIMIT := 0.14
const DESCEND_LOOKS: Array[float] = [0.55, 0.85, 1.15]
const DESCEND_DROP_MIN := 1.0
const DESCEND_WALL_DEPTHS: Array[float] = [0.55, 0.95, 1.35]
const DESCEND_WALL_RADII: Array[float] = [0.0, 0.10, 0.20]
const DESCEND_RISE_FRAC := 0.40
const DESCEND_DURATION := 0.28
const CAPSULE_RADIUS := 0.35
const CAPSULE_HEIGHT := 1.8

const LUNGE_DURATION := 0.24
const LUNGE_COOLDOWN := 0.35
const LUNGE_SPEED := 12.5
const LUNGE_COST := 0.25
const GLASS_LUNGE_UP_SCALE := 0.35
const GLASS_LUNGE_SIDE_SCALE := 0.85
const KICK_OUT := 6.5
const KICK_UP := 8.0
const KICK_COST := 0.15
const DROP_NUDGE := 0.6
const RELATCH_CD := 0.25
const EXHAUST_RELATCH_CD := 0.35
const FAIL_CATCH_CD := 0.20
const JUMP_BUFFER_TIME := 0.12
const MIN_LATCH_GRIP := 0.05
const MAX_LATCH_DOWN_PITCH := -0.85
const AIR_LATCH_DOWN_PITCH := -1.35
const AIR_EYE_MIN_Y := -0.95
const AIR_DOWN_MAX_VY := 0.5
const SLIDE_DOWN_FOV := 2.0
const SLIDE_DOWN_MIN_SPEED := 2.8
const CATCH_FREE_SPEED := 4.0
const MAX_CATCH_SPEED := 13.5
const MAX_CATCH_COST := 0.35
const MAX_CATCH_SLIDE := 3.2

const CLIMB_DRAIN := 0.24
const IDLE_HANG_DRAIN := 0.045
const GLASS_DRAIN := 0.38
const REFILL_RATE := 0.65
const CLUTCH_DURATION := 0.35
const GLASS_SLIDE_SPEED := 2.8
const SLIP_INTERVAL_MIN := 0.9
const SLIP_INTERVAL_MAX := 1.2
const SLIP_BURST_TIME := 0.22
const SLIP_BURST_SPEED := 4.5
const IDLE_SLIDE_SPEED := 0.5
const CLUTCH_SLIP_SPEED := 1.2
const WIND_DRAIN_SCALE := 35.0
const WIND_STRIP_ACCEL := 18.0
const SURF_INTERVAL := 0.1
const PROMPT_PROBE_INTERVAL := 0.08
const PROMPT_HYSTERESIS := 0.12

var grip := 1.0
var slip_factor := 0.0

var _player: Player
var _ray := PhysicsRayQueryParameters3D.new()
var _sphere := SphereShape3D.new()
var _shape_q := PhysicsShapeQueryParameters3D.new()
var _clearance_capsule := CapsuleShape3D.new()
var _clearance_q := PhysicsShapeQueryParameters3D.new()
var _body_probe := PhysicsTestMotionParameters3D.new()
var _body_probe_res := PhysicsTestMotionResult3D.new()

var _wall: Object
var _climb_pos := Vector3.ZERO
var _climb_normal := Vector3.ZERO
var _smooth_normal := Vector3.ZERO
var _wall_hit := {}
var _wall_local_pos := Vector3.ZERO
var _wall_local_normal := Vector3.ZERO
var _lost_wall_timer := 0.0
var _since_latch := 0.0

var _relatch_cd := 0.0
var _lunge_cd := 0.0
var _surf_cd := 0.0
var _jump_buffer := 0.0
var _tangent_vel := Vector3.ZERO
var _slide_vel := Vector2.ZERO
var _prev_jump := false
var _prev_sprint := false
var _prev_dive := false
var _jump_just := false
var _lunge_just := false
var _drop_just := false
var _jump_armed := true
var _drop_armed := true
var _clutch_used := false
var _clutch_timer := 0.0
var _lunge_timer := 0.0
var _lunge_dir := Vector3.ZERO
var _lunge_is_clutch := false
var _slip_timer := SLIP_INTERVAL_MIN
var _slip_burst := 0.0

var _mantle_active := false
var _mantle_start := Vector3.ZERO
var _mantle_apex := Vector3.ZERO
var _mantle_end := Vector3.ZERO
var _mantle_rise_frac := 0.55
var _mantle_duration := 0.28
var _mantle_t := 0.0
var _mantle_stuck_t := 0.0
var _mantle_collider: Object
var _mantle_end_local := Vector3.ZERO
var _mantle_point := Vector3.ZERO
var _mantle_to_climb := false
var _mantle_from_climb := false
var _mantle_fallback_normal := Vector3.ZERO
var _mantle_wall_hit := {}
var _mantle_wall_local_pos := Vector3.ZERO
var _mantle_wall_local_normal := Vector3.ZERO

var _step_dist := 0.0
var _lunge_feel := 0.0
var _slide_down_feel := 0.0
var _fail_shudder := 0.0
var _prompt_cd := 0.0
var _can_descend := false
var _descend_hold := 0.0
var _can_grab := false
var _grab_hold := 0.0


func setup(p: Player) -> void:
	_player = p
	var ex: Array[RID] = [p.get_rid()]
	_ray.exclude = ex
	_ray.collision_mask = 1
	_shape_q.shape = _sphere
	_shape_q.exclude = ex
	_shape_q.collision_mask = 1
	_clearance_capsule.radius = CAPSULE_RADIUS - 0.04
	_clearance_capsule.height = CAPSULE_HEIGHT - 0.08
	_clearance_q.shape = _clearance_capsule
	_clearance_q.exclude = ex
	_clearance_q.collision_mask = p.collision_mask


func begin_frame(dt: float, intent: Dictionary) -> void:
	if _player == null:
		return
	var jump_now := bool(intent.get("jump", false))
	var sprint_now := bool(intent.get("sprint", false))
	var dive_now := bool(intent.get("dive", false))
	_jump_just = jump_now and not _prev_jump
	_lunge_just = sprint_now and not _prev_sprint
	_drop_just = dive_now and not _prev_dive
	if _jump_just:
		_jump_buffer = JUMP_BUFFER_TIME
	else:
		_jump_buffer = maxf(_jump_buffer - dt, 0.0)
	if not jump_now:
		_jump_armed = true
	if not dive_now:
		_drop_armed = true
	_prev_jump = jump_now
	_prev_sprint = sprint_now
	_prev_dive = dive_now
	_relatch_cd = maxf(_relatch_cd - dt, 0.0)
	_lunge_cd = maxf(_lunge_cd - dt, 0.0)
	_surf_cd = maxf(_surf_cd - dt, 0.0)
	var grounded := _player.state == Player.WALK and _player.is_on_floor() and not _mantle_active
	if _player.state == Player.SWIM or grounded:
		grip = minf(grip + REFILL_RATE * dt, 1.0)
		_clutch_used = false
		_clutch_timer = 0.0
	_lunge_feel = maxf(_lunge_feel - dt / LUNGE_DURATION, 0.0)
	var feel := _feel()
	if feel != null:
		if _lunge_feel > 0.0:
			feel.set_channel(&"climb_lunge", Vector3.UP * 0.04 * _lunge_feel, Vector3.ZERO, 4.5 * _lunge_feel)
		else:
			feel.clear_channel(&"climb_lunge")
	_fail_shudder = maxf(_fail_shudder - dt, 0.0)
	_sync_shudder()


func _feel() -> CameraFeel:
	if _player == null:
		return null
	return _player.camera_feel


func _clear_feel() -> void:
	var feel := _feel()
	if feel == null:
		return
	feel.clear_channel(&"climb_bob")
	feel.clear_channel(&"climb_slide")
	feel.clear_channel(&"climb_lunge")
	feel.clear_channel(&"climb_mantle")
	feel.clear_shudder(&"climb_shudder")


func _sync_shudder() -> void:
	var feel := _feel()
	if feel == null:
		return
	if _slip_burst > 0.0 or in_clutch() or _fail_shudder > 0.0:
		feel.set_shudder(&"climb_shudder", 1.0, 1.0 if _fail_shudder > 0.0 else 0.0)
	elif is_climbing() and _slide_down_feel > 0.05:
		feel.set_shudder(&"climb_shudder", 0.35 * _slide_down_feel, 0.25)
	else:
		feel.clear_shudder(&"climb_shudder")


func is_mantling() -> bool:
	return _mantle_active


func is_climbing() -> bool:
	return _player != null and _player.state == Player.CLIMB


func in_clutch() -> bool:
	return _clutch_timer > 0.0 and is_climbing()


func is_slipping() -> bool:
	return _slip_burst > 0.0 or (is_climbing() and slip_factor >= 0.9)


func can_edge_descend() -> bool:
	if _player != null and (_player.held_toy != null or _player.can_hold_toy()):
		return false
	return _can_descend


func can_climb_grab() -> bool:
	return _can_grab


func can_climb_lunge() -> bool:
	return is_climbing() and (grip > 0.0 or in_clutch())


func is_lunge_ready() -> bool:
	return can_climb_lunge() and _lunge_cd <= 0.0 and _lunge_timer <= 0.0


func can_climb_kick() -> bool:
	return is_climbing() and (grip > 0.0 or in_clutch())


func can_climb_drop() -> bool:
	return is_climbing()


func clear_prompts() -> void:
	_prompt_cd = 0.0
	_can_descend = false
	_descend_hold = 0.0
	_can_grab = false
	_grab_hold = 0.0


func update_prompts(dt: float, intent: Dictionary, look_pitch: float, from_water: bool) -> void:
	if _player == null or _player.city == null or not _player.active or _player.state == Player.DEAD \
			or is_climbing() or is_mantling() or _relatch_cd > 0.0 or grip <= MIN_LATCH_GRIP \
			or bool(intent.get("siphon", false)) or bool(intent.get("spray", false)):
		clear_prompts()
		return
	var on_floor := not from_water and _player.is_on_floor()
	var allow_down_air := not from_water and not on_floor and _player.velocity.y <= AIR_DOWN_MAX_VY
	if not on_floor:
		_can_descend = false
		_descend_hold = 0.0
	var falling_too_fast := -_player.velocity.y > MAX_CATCH_SPEED
	if falling_too_fast:
		_can_grab = false
		_grab_hold = 0.0
	_descend_hold = maxf(_descend_hold - dt, 0.0)
	_grab_hold = maxf(_grab_hold - dt, 0.0)
	_prompt_cd = maxf(_prompt_cd - dt, 0.0)
	if _prompt_cd <= 0.0:
		_prompt_cd = PROMPT_PROBE_INTERVAL
		if on_floor and not _find_edge_descend(intent).is_empty():
			_can_descend = true
			_descend_hold = PROMPT_HYSTERESIS
		var min_pitch := AIR_LATCH_DOWN_PITCH if allow_down_air else MAX_LATCH_DOWN_PITCH
		if not falling_too_fast and look_pitch > min_pitch:
			var hit := _probe_grab(_forward_flat(), allow_down_air)
			if not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y:
				_can_grab = true
				_grab_hold = PROMPT_HYSTERESIS
	if _descend_hold <= 0.0:
		_can_descend = false
	if _grab_hold <= 0.0:
		_can_grab = false


func wall_contact() -> Dictionary:
	if _wall != null and is_instance_valid(_wall):
		return {"collider": _wall, "position": _climb_pos}
	return {}


func release(cooldown := RELATCH_CD) -> void:
	if _player == null:
		return
	var was_mantle := _mantle_active
	_mantle_active = false
	_mantle_to_climb = false
	_mantle_from_climb = false
	_mantle_fallback_normal = Vector3.ZERO
	_mantle_wall_hit = {}
	_mantle_collider = null
	_mantle_stuck_t = 0.0
	if _player.state == Player.CLIMB or was_mantle:
		_player.state = Player.WALK
	_wall = null
	_wall_hit = {}
	_tangent_vel = Vector3.ZERO
	_slide_vel = Vector2.ZERO
	_lost_wall_timer = 0.0
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_slide_down_feel = 0.0
	_relatch_cd = cooldown
	_player.peak_y = _player.global_position.y
	clear_prompts()
	_clear_feel()


func reset_on_death() -> void:
	_mantle_active = false
	_mantle_to_climb = false
	_mantle_from_climb = false
	_mantle_fallback_normal = Vector3.ZERO
	_mantle_wall_hit = {}
	_mantle_collider = null
	_mantle_stuck_t = 0.0
	_wall = null
	_wall_hit = {}
	_climb_normal = Vector3.ZERO
	_smooth_normal = Vector3.ZERO
	_tangent_vel = Vector3.ZERO
	_slide_vel = Vector2.ZERO
	_lost_wall_timer = 0.0
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_relatch_cd = 0.0
	_jump_buffer = 0.0
	_step_dist = 0.0
	_lunge_feel = 0.0
	_slide_down_feel = 0.0
	_fail_shudder = 0.0
	clear_prompts()
	_clear_feel()


func try_wall(intent: Dictionary, look_pitch: float, from_water: bool) -> bool:
	if _player == null or _relatch_cd > 0.0 or _player.city == null:
		return false
	if bool(intent.get("siphon", false)) or bool(intent.get("spray", false)):
		return false
	if grip <= MIN_LATCH_GRIP:
		return false
	var on_floor := not from_water and _player.is_on_floor()
	if on_floor and _drop_just and _drop_armed:
		if _try_edge_descend(intent):
			_jump_buffer = 0.0
			return true
	var allow_down_air := not from_water and not on_floor and _player.velocity.y <= AIR_DOWN_MAX_VY
	var min_pitch := AIR_LATCH_DOWN_PITCH if allow_down_air else MAX_LATCH_DOWN_PITCH
	if look_pitch <= min_pitch:
		return false
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	var jump_now := bool(intent.get("jump", false))
	var jump_trigger := _jump_just or _jump_buffer > 0.0
	if on_floor:
		if m.y >= -0.35 or not _jump_just:
			return false
	else:
		if not (jump_trigger or jump_now):
			return false
	var fwd := _forward_flat()
	if m.y < -0.20 and _try_mantle_ahead(fwd, false):
		_jump_buffer = 0.0
		return true
	var hit := _probe_grab(fwd, allow_down_air)
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if n.y >= _floor_cos():
		if _try_mantle_from_hit(hit, fwd, false):
			_jump_buffer = 0.0
			return true
		return false
	if n.y < OVERHANG_MIN_Y:
		return false
	var enter_clutch := false
	var catch_slide := 0.0
	var fall_speed := maxf(-_player.velocity.y, 0.0)
	if fall_speed > MAX_CATCH_SPEED:
		_fail_shudder = 0.18
		_relatch_cd = FAIL_CATCH_CD
		_sync_shudder()
		return false
	if fall_speed > CATCH_FREE_SPEED:
		var t := clampf((fall_speed - CATCH_FREE_SPEED) / (MAX_CATCH_SPEED - CATCH_FREE_SPEED), 0.0, 1.0)
		grip = maxf(grip - lerpf(0.0, MAX_CATCH_COST, t), 0.0)
		catch_slide = -lerpf(0.0, MAX_CATCH_SLIDE, t)
		if grip <= 0.0:
			if _clutch_used:
				_fail_shudder = 0.18
				_relatch_cd = FAIL_CATCH_CD
				_sync_shudder()
				return false
			enter_clutch = true
	_jump_buffer = 0.0
	return _enter_climb(hit, enter_clutch, catch_slide)


func step_climb(dt: float, intent: Dictionary, wind_accel: Vector3, water_chest: float, water_head: float) -> void:
	if _player == null or _player.state != Player.CLIMB:
		return
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	if water_head > 0.0:
		release(0.15)
		_player.state = Player.SWIM
		return
	if _drop_just and _drop_armed:
		var drop_n := _smooth_normal.normalized() if _smooth_normal.length_squared() > 0.0001 else Vector3.ZERO
		release(RELATCH_CD)
		_player.velocity = drop_n * DROP_NUDGE
		return
	if _jump_just and _jump_armed:
		var can_kick := false
		if in_clutch():
			grip = 0.0
			_clutch_used = true
			can_kick = true
		elif grip > 0.0:
			grip = maxf(grip - KICK_COST, 0.0)
			can_kick = true
		if can_kick:
			var kick_n := _smooth_normal.normalized() if _smooth_normal.length_squared() > 0.0001 else Vector3.ZERO
			var steer := Vector3.ZERO
			var fwd := _forward_flat()
			if fwd.dot(kick_n) > 0.25:
				steer = fwd
			else:
				var w := _player.global_basis * Vector3(m.x, 0.0, m.y)
				w.y = 0.0
				if w.length_squared() > 0.0001:
					steer = w.normalized()
			release(RELATCH_CD)
			_player.velocity = kick_n * KICK_OUT + Vector3.UP * KICK_UP + steer * 2.5
			_player.peak_y = _player.global_position.y
			return
	_player.peak_y = _player.global_position.y
	_since_latch += dt
	if not _sync_moving_wall():
		release(0.15)
		return
	var wall_up := _wall_up(_smooth_normal)
	var wall_right := _wall_right(_smooth_normal, wall_up)
	var into := _wall_into(_smooth_normal)
	if _surf_cd <= 0.0:
		_surf_cd = SURF_INTERVAL
		if not _wall_hit.is_empty():
			slip_factor = _read_slip(_wall_hit)
	if _lunge_just and _lunge_cd <= 0.0:
		var lunge_allowed := false
		if grip > 0.0:
			grip = maxf(grip - LUNGE_COST, 0.0)
			lunge_allowed = true
			if grip <= 0.0:
				_start_clutch()
		elif in_clutch():
			_clutch_timer = 0.0
			_clutch_used = true
			_lunge_is_clutch = true
			lunge_allowed = true
		if lunge_allowed:
			var dir := wall_right * m.x + wall_up * clampf(-m.y, 0.0, 1.0)
			if dir.length() < 0.1:
				dir = wall_up
			_lunge_dir = dir.normalized()
			_lunge_timer = LUNGE_DURATION
			_lunge_cd = LUNGE_COOLDOWN
			_slip_burst = 0.0
			_slip_timer = _slip_interval()
			_lunge_feel = 1.0
			var lunge_feel_node := _feel()
			if lunge_feel_node != null:
				lunge_feel_node.set_channel(&"climb_lunge", Vector3.UP * 0.04, Vector3.ZERO, 4.5)
	var lunge_active := _lunge_timer > 0.0
	if lunge_active:
		var frac := clampf(_lunge_timer / LUNGE_DURATION, 0.0, 1.0)
		var ease_out := pow(frac, 0.25)
		var dir := _lunge_dir
		if slip_factor >= 0.9:
			var d_right := dir.dot(wall_right)
			var d_up := dir.dot(wall_up)
			dir = wall_right * d_right * GLASS_LUNGE_SIDE_SCALE + wall_up * d_up * GLASS_LUNGE_UP_SCALE
		_tangent_vel = dir * (LUNGE_SPEED * ease_out)
	else:
		var up_input := -m.y
		var v_up := (CLIMB_SPEED if up_input >= 0.0 else CLIMB_DOWN_SPEED) * up_input
		var desired := wall_right * m.x * CLIMB_SPEED + wall_up * v_up
		_tangent_vel = _tangent_vel.move_toward(desired, CLIMB_ACCEL * dt)
	_tangent_vel -= _smooth_normal * _tangent_vel.dot(_smooth_normal)
	var slide_decay := exp(-10.0 * dt)
	_slide_vel = (_slide_vel * slide_decay).move_toward(Vector2.ZERO, 12.0 * dt)
	var extra_slide := wall_right * _slide_vel.x + wall_up * _slide_vel.y
	var moving := _tangent_vel.length() > 0.15
	var down_speed := maxf(-_tangent_vel.dot(wall_up), 0.0)
	var fast_sliding := not lunge_active and down_speed >= SLIDE_DOWN_MIN_SPEED
	var slide_target := clampf((down_speed - SLIDE_DOWN_MIN_SPEED) / maxf(CLIMB_DOWN_SPEED - SLIDE_DOWN_MIN_SPEED, 0.1), 0.0, 1.0) if fast_sliding else 0.0
	_slide_down_feel = move_toward(_slide_down_feel, slide_target, 10.0 * dt)
	var feel := _feel()
	if feel != null:
		if _slide_down_feel > 0.02:
			feel.clear_channel(&"climb_bob")
			feel.set_channel(&"climb_slide", Vector3(0.0, -0.025 * _slide_down_feel, 0.0), Vector3.ZERO, SLIDE_DOWN_FOV * _slide_down_feel)
		else:
			feel.clear_channel(&"climb_slide")
			if moving:
				var ph := _step_dist / 0.55 * PI
				feel.set_channel(&"climb_bob", Vector3(sin(ph) * 0.022, sin(ph * 2.0) * 0.032, 0.0), Vector3(0.0, 0.0, sin(ph) * deg_to_rad(1.5)))
			else:
				feel.clear_channel(&"climb_bob")
	var angle_drain := 1.0 + clampf(-_smooth_normal.y / maxf(-OVERHANG_MIN_Y, 0.01), 0.0, 1.0) * 2.0
	var slip_vel := Vector3.ZERO
	if slip_factor >= 0.9:
		slip_vel -= wall_up * GLASS_SLIDE_SPEED
		grip = maxf(grip - GLASS_DRAIN * dt, 0.0)
	elif slip_factor >= 0.35:
		if moving:
			_slip_timer -= dt
			if _slip_timer <= 0.0:
				_slip_burst = SLIP_BURST_TIME
				_slip_timer = _slip_interval()
			grip = maxf(grip - CLIMB_DRAIN * angle_drain * (1.0 + 1.4 * slip_factor) * dt, 0.0)
		else:
			grip = maxf(grip - IDLE_HANG_DRAIN * angle_drain * dt, 0.0)
		if _slip_burst > 0.0:
			_slip_burst = maxf(_slip_burst - dt, 0.0)
			slip_vel -= wall_up * SLIP_BURST_SPEED
		if slip_factor >= 0.65 and not moving:
			slip_vel -= wall_up * IDLE_SLIDE_SPEED
	else:
		if moving:
			grip = maxf(grip - CLIMB_DRAIN * angle_drain * dt, 0.0)
		else:
			grip = maxf(grip - IDLE_HANG_DRAIN * angle_drain * dt, 0.0)
	var wind_len := wind_accel.length()
	var wind_drift := Vector3.ZERO
	if wind_len > 0.1:
		if wind_len >= WIND_STRIP_ACCEL:
			var fling := wind_accel * 0.35 + _smooth_normal * 3.0
			var base := _tangent_vel
			release(EXHAUST_RELATCH_CD)
			_player.velocity = base + fling
			return
		grip = maxf(grip - (wind_len / WIND_DRAIN_SCALE) * dt, 0.0)
		var wind_t := wind_accel - _smooth_normal * wind_accel.dot(_smooth_normal)
		wind_drift = wind_t * 0.35
	var clutch_slide := Vector3.ZERO
	if grip <= 0.0 and not lunge_active:
		if not _clutch_used and _clutch_timer <= 0.0:
			_start_clutch()
		if _clutch_timer > 0.0:
			_clutch_timer = maxf(_clutch_timer - dt, 0.0)
			clutch_slide = -wall_up * CLUTCH_SLIP_SPEED
			if _clutch_timer <= 0.0:
				_clutch_used = true
				release(EXHAUST_RELATCH_CD)
				return
		elif _clutch_used:
			release(EXHAUST_RELATCH_CD)
			return
	var total_vel := _tangent_vel + extra_slide + slip_vel + clutch_slide + wind_drift
	var total_step := total_vel * dt
	var lunge_up := lunge_active and _lunge_dir.dot(wall_up) > 0.1
	var pushing_up := m.y < -0.15 or lunge_up
	var pushing_down := m.y > 0.25 and not lunge_up
	var prev_anchor_pos := _climb_pos
	var prev_anchor_normal := _climb_normal
	var prev_wall := _wall
	var clamp_up := false
	var up_step := total_step.dot(wall_up)
	if up_step > 0.001:
		var ceil_ny := CEIL_LUNGE_MIN_Y if lunge_active else OVERHANG_MIN_Y
		var ceil_probe := wall_up * (up_step + 0.06)
		var ceil_hit := _check_ceiling_ahead(ceil_probe, ceil_ny, wall_up)
		if ceil_hit.is_empty() and absf(total_step.dot(wall_right)) > 0.02:
			ceil_probe = total_step + wall_up * 0.06
			ceil_hit = _check_ceiling_ahead(ceil_probe, ceil_ny, wall_up)
		if not ceil_hit.is_empty():
			clamp_up = true
			var safe_up := maxf((up_step + 0.06) * float(ceil_hit.safe_fraction) - 0.02, 0.0)
			var trim := maxf(up_step - safe_up, 0.0)
			if trim > 0.0:
				total_step -= wall_up * trim
			_clamp_upward_lunge(wall_up, wall_right)
			lunge_active = _lunge_timer > 0.0
			lunge_up = lunge_active and _lunge_dir.dot(wall_up) > 0.1
	var substeps := maxi(1, int(ceilf(total_step.length() / SUBSTEP_MAX)))
	var step_chunk := total_step / float(substeps)
	for _s in substeps:
		var sample := _sample_wall(_climb_pos + step_chunk)
		var kind: String = sample.get("kind", "miss")
		if kind == "walkable":
			var hit_pos: Vector3 = sample.position
			if pushing_down and hit_pos.y <= _player.global_position.y + 0.55 and _has_walkable_floor_under_feet():
				release(0.15)
				_player.velocity.y = maxf(_player.velocity.y, -0.5)
				return
			if pushing_up or hit_pos.y >= _player.global_position.y + 0.15:
				if _try_mantle_from_hit(sample, into, true):
					return
				var cont := _probe_step_continuation(hit_pos, sample.normal, wall_up, into)
				if not cont.is_empty():
					_adopt_sample(cont, dt / float(substeps))
					_lost_wall_timer = 0.0
					continue
				# Smooth round-slope crest: only step into WALK when on a genuine sloped face
				# with verified full capsule headroom and walkable ground ahead.
				if _smooth_normal.y >= 0.20 and _can_step_onto_crest(into):
					var exit_vel := into * 3.5 + Vector3.UP * 2.2
					release(0.18)
					_player.velocity = exit_vel
					return
			# Blocked by a low ceiling over the ledge: hold current anchor instead of falling.
			clamp_up = true
			break
		elif kind == "climbable":
			_adopt_sample(sample, dt / float(substeps))
			_lost_wall_timer = 0.0
			wall_up = _wall_up(_smooth_normal)
			wall_right = _wall_right(_smooth_normal, wall_up)
			into = _wall_into(_smooth_normal)
		elif kind == "overhang_reject":
			# Steep ceiling overhang: clamp upward motion at current anchor instead of dropping.
			clamp_up = true
			break
		else:
			if pushing_up and _try_mantle_ahead(into, true):
				return
			var hold := _verify_current_anchor()
			if not hold.is_empty():
				_adopt_sample(hold, dt / float(substeps))
				_lost_wall_timer = 0.0
				if lunge_active and not _lunge_is_clutch:
					_lunge_timer = 0.0
					lunge_active = false
				_tangent_vel *= 0.25
				total_vel *= 0.25
				break
			_lost_wall_timer += dt / float(substeps)
			if _lost_wall_timer >= LOST_WALL_GRACE:
				if _try_mantle_ahead(into, true):
					return
				var fling_vel := total_vel.limit_length(6.5) if lunge_active else Vector3.ZERO
				release(0.15)
				if fling_vel.length_squared() > 0.0001:
					_player.velocity = fling_vel
				return
			break
	if clamp_up:
		_tangent_vel -= wall_up * maxf(_tangent_vel.dot(wall_up), 0.0)
		_slide_vel.y = minf(_slide_vel.y, 0.0)
		total_vel -= wall_up * maxf(total_vel.dot(wall_up), 0.0)
		_clamp_upward_lunge(wall_up, wall_right)
		lunge_active = _lunge_timer > 0.0
	if pushing_up and not clamp_up and _head_cleared_lip(wall_up, into):
		if _try_mantle_ahead(into, true):
			return
	var target_standoff := _target_standoff(_smooth_normal)
	var actual_chest := _player.global_position + Vector3.UP * CHEST
	var to_anchor := _climb_pos - actual_chest
	var current_dist := -to_anchor.dot(_smooth_normal)
	var normal_vel := _smooth_normal * clampf((target_standoff - current_dist) * 10.0, -6.0, 6.0)
	var tangent_err := to_anchor + _smooth_normal * current_dist
	var sync_vel := Vector3.ZERO
	var err_len := tangent_err.length()
	if err_len > 0.22:
		sync_vel = tangent_err.normalized() * minf((err_len - 0.22) * 5.0, 3.0)
		if _player.is_on_floor() and sync_vel.y < 0.0:
			sync_vel.y = 0.0
		if clamp_up and sync_vel.y > 0.0:
			sync_vel.y = 0.0
	var carry := _carry(_wall, _climb_pos)
	var prev_pos := _player.global_position
	_player.velocity = total_vel + normal_vel + sync_vel + carry
	_player.move_and_slide()
	var moved := _player.global_position.distance_to(prev_pos)
	_step_dist += moved
	var hit_ceiling := _player.is_on_ceiling()
	if not hit_ceiling:
		var post_ceil_ny := CEIL_LUNGE_MIN_Y if lunge_active else OVERHANG_MIN_Y
		for i in _player.get_slide_collision_count():
			if _player.get_slide_collision(i).get_normal().y < post_ceil_ny:
				hit_ceiling = true
				break
	if hit_ceiling:
		_tangent_vel -= wall_up * maxf(_tangent_vel.dot(wall_up), 0.0)
		_slide_vel.y = minf(_slide_vel.y, 0.0)
		_clamp_upward_lunge(wall_up, wall_right)
		lunge_active = _lunge_timer > 0.0
	var chest_after := _player.global_position + Vector3.UP * CHEST
	var anchor_gap := (_climb_pos + _smooth_normal * target_standoff) - chest_after
	var tangent_drift := (_climb_pos - chest_after) - _smooth_normal * (_climb_pos - chest_after).dot(_smooth_normal)
	if hit_ceiling or tangent_drift.length() > 0.35 or anchor_gap.length() > 1.25:
		var reanchor := _reanchor_from_body(chest_after)
		if not reanchor.is_empty():
			_adopt_sample(reanchor, dt)
		elif prev_wall != null and is_instance_valid(prev_wall) and (hit_ceiling or tangent_drift.length() > 0.35):
			_climb_pos = prev_anchor_pos
			_climb_normal = prev_anchor_normal
			_wall = prev_wall
			_store_wall_local()
		anchor_gap = (_climb_pos + _smooth_normal * _target_standoff(_smooth_normal)) - chest_after
	if _since_latch > 0.20 and anchor_gap.length() > 1.65:
		release(0.15)
		return
	var sliding_down := slip_vel.y < -0.5 or clutch_slide.y < -0.5 or -_tangent_vel.dot(wall_up) > 0.5
	if _player.is_on_floor() and (m.y > 0.35 or (sliding_down and _has_walkable_floor_under_feet())):
		release(0.15)
		_player.velocity.y = maxf(_player.velocity.y, -0.5)
		return
	if water_chest > Player.SWIM_DEPTH and _player.velocity.y < -0.2:
		release(0.15)
		_player.state = Player.SWIM
		return
	if lunge_active:
		_lunge_timer = maxf(_lunge_timer - dt, 0.0)
		if _lunge_timer <= 0.0 and _lunge_is_clutch:
			_lunge_is_clutch = false
			if _player.state == Player.CLIMB:
				release(EXHAUST_RELATCH_CD)
	_sync_shudder()


func step_mantle(dt: float, intent: Dictionary) -> void:
	if not _mantle_active or _player == null:
		var idle_feel := _feel()
		if idle_feel != null:
			idle_feel.clear_channel(&"climb_mantle")
		return
	if _mantle_to_climb and (_mantle_collider == null or not is_instance_valid(_mantle_collider)):
		_mantle_active = false
		_mantle_to_climb = false
		_mantle_from_climb = false
		_mantle_fallback_normal = Vector3.ZERO
		_mantle_wall_hit = {}
		_mantle_collider = null
		_player.state = Player.WALK
		_player.velocity = Vector3.ZERO
		_player.peak_y = _player.global_position.y
		var abort_feel := _feel()
		if abort_feel != null:
			abort_feel.clear_channel(&"climb_mantle")
		return
	if _mantle_collider != null and is_instance_valid(_mantle_collider) and _mantle_collider is RigidBody3D:
		var body := _mantle_collider as RigidBody3D
		var updated_end := body.to_global(_mantle_end_local)
		var shift := updated_end - _mantle_end
		_mantle_start += shift
		_mantle_apex += shift
		_mantle_end = updated_end
		_mantle_point = updated_end
		if _mantle_to_climb:
			_mantle_wall_hit["position"] = body.to_global(_mantle_wall_local_pos)
			var wn := body.global_basis * _mantle_wall_local_normal
			if wn.length_squared() > 0.0001:
				_mantle_wall_hit["normal"] = wn.normalized()
	var new_t := minf(_mantle_t + dt / maxf(_mantle_duration, 0.01), 1.0)
	var feel := _feel()
	if feel != null:
		feel.set_channel(&"climb_mantle", Vector3(0.0, -0.08 * (1.0 - smoothstep(0.0, 0.6, clampf(new_t, 0.0, 1.0))), 0.0))
	var desired_pos := _mantle_position(new_t)
	var to_desired := desired_pos - _player.global_position
	var prev_pos := _player.global_position
	var vel := to_desired / maxf(dt, 0.001)
	if vel.length() > 12.0:
		vel = vel.normalized() * 12.0
	_player.velocity = vel
	_player.move_and_slide()
	var moved := _player.global_position.distance_to(prev_pos)
	var wanted := to_desired.length()
	if wanted > 0.01 and moved < wanted * 0.15:
		_mantle_stuck_t += dt
		if _mantle_stuck_t >= MANTLE_STUCK_LIMIT:
			var recover_climb := not _mantle_to_climb and _mantle_from_climb and not _player.is_on_floor()
			var fallback_n := _mantle_fallback_normal
			_mantle_active = false
			_mantle_to_climb = false
			_mantle_from_climb = false
			_mantle_fallback_normal = Vector3.ZERO
			_mantle_wall_hit = {}
			_mantle_collider = null
			if feel != null:
				feel.clear_channel(&"climb_mantle")
			if recover_climb:
				var recover := _reanchor_from_body(_player.global_position + Vector3.UP * CHEST, fallback_n)
				if not recover.is_empty():
					_enter_climb(recover, false, 0.0)
					return
			_player.state = Player.WALK
			_player.velocity = Vector3.ZERO
			_player.peak_y = _player.global_position.y
			return
	else:
		_mantle_stuck_t = 0.0
	_mantle_t = new_t
	if _mantle_t >= 1.0:
		var to_climb := _mantle_to_climb
		var wall_hit := _mantle_wall_hit
		_mantle_active = false
		_mantle_to_climb = false
		_mantle_from_climb = false
		_mantle_fallback_normal = Vector3.ZERO
		_mantle_wall_hit = {}
		_mantle_collider = null
		if feel != null:
			feel.clear_channel(&"climb_mantle")
		if to_climb:
			var col: Object = wall_hit.get("collider")
			if col != null and is_instance_valid(col):
				_enter_climb(wall_hit, false, 0.0)
				if bool(intent.get("dive", false)):
					_drop_armed = false
			else:
				_player.state = Player.WALK
				_player.velocity = Vector3.ZERO
				_player.peak_y = _player.global_position.y
			return
		_player.state = Player.WALK
		_player.peak_y = _player.global_position.y
		var m: Vector2 = intent.get("move", Vector2.ZERO)
		if m.y < -0.25:
			_player.velocity = _forward_flat() * MANTLE_CARRY_SPEED + Vector3.DOWN * 0.25
		else:
			_player.velocity = Vector3.DOWN * 0.25


func _enter_climb(hit: Dictionary, enter_clutch: bool, catch_slide: float) -> bool:
	_player.state = Player.CLIMB
	_player.velocity = Vector3.ZERO
	_player.peak_y = _player.global_position.y
	_tangent_vel = Vector3.ZERO
	_slide_vel = Vector2(0.0, catch_slide)
	_wall = hit.get("collider")
	_climb_pos = hit.get("position", _player.global_position + Vector3.UP * CHEST)
	_climb_normal = (hit.get("normal", Vector3.FORWARD) as Vector3).normalized()
	_smooth_normal = _climb_normal
	_wall_hit = hit
	_store_wall_local()
	_lost_wall_timer = 0.0
	_since_latch = 0.0
	_jump_armed = false
	var feel := _feel()
	if feel != null:
		feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, -0.055, 0.0))
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	_surf_cd = 0.0
	_step_dist = 0.0
	_slide_down_feel = 0.0
	clear_prompts()
	slip_factor = _read_slip(_wall_hit)
	_slip_timer = _slip_interval()
	if enter_clutch:
		_start_clutch()
	_sync_shudder()
	return true


func _start_clutch() -> void:
	if _clutch_used:
		return
	if _clutch_timer <= 0.0:
		_clutch_timer = CLUTCH_DURATION
		_sync_shudder()


func _floor_cos() -> float:
	return cos(_player.floor_max_angle)


## Extra chest standoff so the rigid vertical capsule clears positive slopes at its feet and overhangs at its head.
func _target_standoff(n: Vector3) -> float:
	var below := maxf(n.y, 0.0) * (CHEST - CAPSULE_RADIUS)
	var above := maxf(-n.y, 0.0) * (CAPSULE_HEIGHT - CAPSULE_RADIUS - CHEST)
	return STANDOFF + below + above


func _read_slip(hit: Dictionary) -> float:
	if _player == null or _player.city == null or hit.is_empty():
		return 0.0
	if hit.has("collider") and hit.collider != null and not is_instance_valid(hit.collider):
		return slip_factor
	return Surface.slip_factor(Surface.read_hit(_player.city, hit))


func _slip_interval() -> float:
	return randf_range(SLIP_INTERVAL_MIN, SLIP_INTERVAL_MAX) / maxf(0.5 + slip_factor, 0.5)


func _forward_flat() -> Vector3:
	if _player == null:
		return Vector3.FORWARD
	var f := -_player.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


func _wall_into(n: Vector3) -> Vector3:
	var into := Vector3(-n.x, 0.0, -n.z)
	return into.normalized() if into.length_squared() > 0.0001 else _forward_flat()


func _wall_up(n: Vector3) -> Vector3:
	var u := Vector3.UP.slide(n)
	if u.length_squared() < 0.0001:
		return Vector3.UP
	return u.normalized()


func _wall_right(n: Vector3, wall_up: Vector3) -> Vector3:
	var r := wall_up.cross(n)
	if r.length_squared() < 0.0001:
		r = _player.global_basis.x
		r.y = 0.0
	return r.normalized() if r.length_squared() > 0.0001 else Vector3.RIGHT


func _store_wall_local() -> void:
	if _wall != null and is_instance_valid(_wall) and _wall is RigidBody3D:
		var body := _wall as RigidBody3D
		_wall_local_pos = body.to_local(_climb_pos)
		_wall_local_normal = (body.global_basis.inverse() * _climb_normal).normalized()


func _sync_moving_wall() -> bool:
	if _wall == null or not is_instance_valid(_wall):
		return false
	if _wall is RigidBody3D:
		var body := _wall as RigidBody3D
		_climb_pos = body.to_global(_wall_local_pos)
		var wn := body.global_basis * _wall_local_normal
		if wn.length_squared() > 0.0001:
			_climb_normal = wn.normalized()
	return true


func _adopt_sample(sample: Dictionary, dt: float) -> void:
	_wall = sample.get("collider", _wall)
	_climb_pos = sample.get("position", _climb_pos)
	var target_n: Vector3 = sample.get("normal", _climb_normal)
	if target_n.length_squared() > 0.0001:
		_climb_normal = target_n.normalized()
		if _smooth_normal.length_squared() < 0.0001:
			_smooth_normal = _climb_normal
		else:
			var k := 1.0 - exp(-NORMAL_SMOOTH * dt)
			var blended := _smooth_normal.slerp(_climb_normal, clampf(k, 0.0, 1.0))
			_smooth_normal = blended.normalized() if blended.length_squared() > 0.0001 else _climb_normal
	_wall_hit = sample.get("hit", sample)
	_store_wall_local()


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return _player.get_world_3d().direct_space_state.intersect_ray(_ray)


## PEAK-style LineCheck: exact raycast when radius == 0, spherecast via cast_motion + get_rest_info when radius > 0.
func _line_check(from: Vector3, to: Vector3, radius: float) -> Dictionary:
	if radius <= 0.0:
		return _cast(from, to)
	var motion := to - from
	if motion.length_squared() < 0.000001:
		return {}
	var space := _player.get_world_3d().direct_space_state
	_sphere.radius = radius
	_shape_q.transform = Transform3D(Basis.IDENTITY, from)
	_shape_q.motion = motion
	_shape_q.margin = 0.0
	var fractions := space.cast_motion(_shape_q)
	if fractions.size() < 2:
		return {}
	if fractions[0] >= 1.0 and fractions[1] >= 1.0:
		return {}
	if fractions[0] <= 0.0 and fractions[1] <= 0.0:
		return {}
	var hit_t := minf(fractions[1] + 0.004, 1.0)
	_shape_q.transform = Transform3D(Basis.IDENTITY, from + motion * hit_t)
	_shape_q.motion = Vector3.ZERO
	_shape_q.margin = 0.008
	var rest := space.get_rest_info(_shape_q)
	if rest.is_empty():
		return {}
	var n: Vector3 = rest.get("normal", Vector3.ZERO)
	if n.length_squared() < 0.0001:
		return {}
	n = n.normalized()
	if n.dot(motion) > 0.0:
		n = -n
	var col := instance_from_id(int(rest.get("collider_id", 0)))
	if col == null or not is_instance_valid(col):
		return {}
	return {
		"position": rest.get("point", from + motion * fractions[0]),
		"normal": n,
		"collider": col,
		"rid": rest.get("rid", RID()),
	}


## PEAK TryToStartWallClimb probe: chest, knee (for 50-65 deg slopes), and eye-look casts with spherecast fallback.
func _probe_grab(fwd: Vector3, allow_down_air := false) -> Dictionary:
	if allow_down_air and _player.camera != null:
		var eye_dir := -_player.camera.global_basis.z
		if eye_dir.y < -0.35:
			var eye_hit := _probe_eye_grab(AIR_EYE_MIN_Y, true)
			if not eye_hit.is_empty():
				return eye_hit
	var chest_origin := _player.global_position + Vector3.UP * CHEST
	var chest_to := chest_origin + fwd * REACH_CHEST
	for r: float in GRAB_RADII:
		var hit := _line_check(chest_origin, chest_to, r)
		if not hit.is_empty():
			return hit
	var knee_origin := _player.global_position + Vector3.UP * KNEE
	var knee_to := knee_origin + fwd * REACH_KNEE
	for r: float in GRAB_RADII:
		var hit := _line_check(knee_origin, knee_to, r)
		if not hit.is_empty() and hit.normal.y < _floor_cos():
			return hit
	return _probe_eye_grab(AIR_EYE_MIN_Y if allow_down_air else -0.65, allow_down_air)


func _probe_eye_grab(min_eye_y: float, wall_only: bool) -> Dictionary:
	if _player.camera == null:
		return {}
	var eye_origin := _player.camera.global_position
	var eye_dir := -_player.camera.global_basis.z
	if eye_dir.y <= min_eye_y:
		return {}
	var eye_to := eye_origin + eye_dir * REACH_EYE
	for r: float in GRAB_RADII:
		var hit := _line_check(eye_origin, eye_to, r)
		if not hit.is_empty() and (not wall_only or hit.normal.y < _floor_cos()):
			return hit
	return {}


## PEAK SampleWall(requested_pos): starts from an unobstructed point outside the current face,
## probes front (inner corners) then back (flat walls, slopes, convex corners, top ledges)
## with expanding spherecasts 0 -> 0.4 m.
func _sample_wall(requested_pos: Vector3) -> Dictionary:
	var origin := _safe_anchor_origin()
	var front_target := requested_pos + _climb_normal * SAMPLE_FRONT
	var back_target := requested_pos - _climb_normal * SAMPLE_BACK
	var hit := _line_check(origin, front_target, 0.0)
	if hit.is_empty():
		for r: float in SAMPLE_RADII:
			hit = _line_check(origin, back_target, r)
			if not hit.is_empty():
				break
	if hit.is_empty():
		return {"kind": "miss"}
	var n: Vector3 = hit.normal
	var kind := "climbable"
	if n.y >= _floor_cos():
		kind = "walkable"
	elif n.y < OVERHANG_MIN_Y:
		kind = "overhang_reject"
	return {
		"kind": kind,
		"position": hit.position,
		"normal": n,
		"collider": hit.collider,
		"hit": hit,
	}


func _safe_anchor_origin() -> Vector3:
	var start := _climb_pos + _climb_normal * 0.04
	var desired := _climb_pos + _climb_normal * ANCHOR_RAY_OUT
	var block := _cast(start, desired)
	if not block.is_empty():
		var dist := start.distance_to(block.position as Vector3)
		return start + _climb_normal * maxf(dist - 0.05, 0.0)
	return desired


func _verify_current_anchor() -> Dictionary:
	var origin := _safe_anchor_origin()
	var target := _climb_pos - _climb_normal * 0.65
	for r: float in [0.0, 0.12]:
		var hit := _line_check(origin, target, r)
		if not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y:
			return {
				"kind": "climbable",
				"position": hit.position,
				"normal": hit.normal,
				"collider": hit.collider,
				"hit": hit,
			}
	return _reanchor_from_body(_player.global_position + Vector3.UP * CHEST)


func _reanchor_from_body(chest: Vector3, hint_normal := Vector3.ZERO) -> Dictionary:
	var n := hint_normal if hint_normal.length_squared() > 0.0001 else _smooth_normal
	if n.length_squared() < 0.0001:
		n = -_forward_flat()
	else:
		n = n.normalized()
	var max_dist := _target_standoff(n) + 0.95
	var origins: Array[Vector3] = [
		chest,
		chest - Vector3.UP * 0.35,
		chest + Vector3.UP * 0.25,
	]
	for origin: Vector3 in origins:
		var to := origin - n * max_dist
		for r: float in [0.0, 0.08, 0.18]:
			var hit := _line_check(origin, to, r)
			if not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y:
				return {
					"kind": "climbable",
					"position": hit.position,
					"normal": hit.normal,
					"collider": hit.collider,
					"hit": hit,
				}
	if _wall != null and is_instance_valid(_wall):
		var dir := _climb_pos - chest
		var d := dir.length()
		if d > 0.05 and d <= max_dist + 0.4:
			var to := chest + dir.normalized() * (d + 0.35)
			for r: float in [0.0, 0.10]:
				var hit := _line_check(chest, to, r)
				if not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y:
					return {
						"kind": "climbable",
						"position": hit.position,
						"normal": hit.normal,
						"collider": hit.collider,
						"hit": hit,
					}
	return {}


func _check_ceiling_ahead(motion: Vector3, min_ceil_ny: float, up_dir: Vector3) -> Dictionary:
	if _player == null or motion.length_squared() < 0.000001:
		return {}
	_body_probe.from = _player.global_transform
	_body_probe.motion = motion
	_body_probe.max_collisions = 4
	if not PhysicsServer3D.body_test_motion(_player.get_rid(), _body_probe, _body_probe_res):
		return {}
	for i in _body_probe_res.get_collision_count():
		var n := _body_probe_res.get_collision_normal(i)
		if n.y < min_ceil_ny and n.dot(up_dir) < -0.25:
			return {
				"normal": n,
				"safe_fraction": _body_probe_res.get_collision_safe_fraction(),
			}
	return {}


func _clamp_upward_lunge(wall_up: Vector3, wall_right: Vector3) -> void:
	if _lunge_timer <= 0.0:
		return
	var up_comp := _lunge_dir.dot(wall_up)
	if up_comp <= 0.05:
		return
	var side_comp := _lunge_dir.dot(wall_right)
	if absf(side_comp) > 0.25:
		_lunge_dir = wall_right * signf(side_comp)
	elif not _lunge_is_clutch:
		_lunge_timer = 0.0


func _has_walkable_floor_under_feet() -> bool:
	if _player == null:
		return false
	var from := _player.global_position + Vector3.UP * 0.25
	var to := _player.global_position - Vector3.UP * 0.35
	for r: float in [0.0, 0.14]:
		var hit := _line_check(from, to, r)
		if not hit.is_empty() and hit.normal.y >= _floor_cos():
			return true
	return false


func _can_step_onto_crest(into: Vector3) -> bool:
	if _player == null:
		return false
	var from := _player.global_position
	var step_pos := from + into * 0.45 + Vector3.UP * 0.20
	var head_y := CAPSULE_HEIGHT - CAPSULE_RADIUS
	if not _line_check(from + Vector3.UP * head_y, step_pos + Vector3.UP * head_y, 0.28).is_empty():
		return false
	var floor_hit := _cast(step_pos + Vector3.UP * 0.25, step_pos - Vector3.UP * 0.65)
	if floor_hit.is_empty() or (floor_hit.normal as Vector3).y < _floor_cos():
		return false
	var land_feet := (floor_hit.position as Vector3) + Vector3.UP * 0.08
	var space := _player.get_world_3d().direct_space_state
	_clearance_q.transform = Transform3D(Basis.IDENTITY, land_feet + Vector3.UP * (CAPSULE_HEIGHT * 0.5))
	_clearance_q.motion = Vector3.ZERO
	_clearance_q.margin = 0.0
	return space.intersect_shape(_clearance_q, 1).is_empty()


## Steps past tiny mid-wall voxel shelves that lack standing room for a full mantle.
func _probe_step_continuation(shelf_pos: Vector3, shelf_normal: Vector3, wall_up: Vector3, into: Vector3) -> Dictionary:
	var from := shelf_pos + shelf_normal * 0.22 + wall_up * 0.18 - into * 0.15
	var to := from + into * 0.95
	for r: float in [0.0, 0.10]:
		var hit := _line_check(from, to, r)
		if not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y:
			return {
				"kind": "climbable",
				"position": hit.position,
				"normal": hit.normal,
				"collider": hit.collider,
				"hit": hit,
			}
	return {}


func _head_cleared_lip(wall_up: Vector3, _into: Vector3) -> bool:
	var head_from := _climb_pos + wall_up * 0.52 + _climb_normal * ANCHOR_RAY_OUT
	var head_to := head_from - _climb_normal * (ANCHOR_RAY_OUT + 0.55)
	return _cast(head_from, head_to).is_empty()


func _try_mantle_from_hit(sample: Dictionary, fwd: Vector3, from_climb: bool) -> bool:
	var lip_pos: Vector3 = sample.position
	var min_rise := MANTLE_MIN_CLIMB if from_climb else MANTLE_MIN_GROUND
	var max_rise := (CHEST + MANTLE_MAX) if from_climb else MANTLE_MAX
	for inward: float in MANTLE_INWARD_OFFSETS:
		var cand := _resolve_landing_spot(lip_pos, fwd, inward, min_rise, max_rise, from_climb)
		if not cand.is_empty():
			return _begin_mantle(cand)
	return false


func _try_mantle_ahead(fwd: Vector3, from_climb: bool) -> bool:
	if _player == null:
		return false
	var from := _player.global_position
	var min_rise := MANTLE_MIN_CLIMB if from_climb else MANTLE_MIN_GROUND
	var max_rise := (CHEST + MANTLE_MAX) if from_climb else MANTLE_MAX
	var chest := from + Vector3.UP * CHEST
	var ceil_hit := _cast(chest, chest + Vector3.UP * (max_rise + 0.45))
	var max_probe_y: float = (float(ceil_hit.position.y) - 0.08) if not ceil_hit.is_empty() else (from.y + max_rise + 0.35)
	if max_probe_y <= from.y + 0.2:
		return false
	var probe_heights: Array[float] = [max_probe_y]
	var mid_probe_y := minf(max_probe_y, from.y + CHEST + 0.65)
	if max_probe_y - mid_probe_y > 0.35:
		probe_heights.append(mid_probe_y)
	for ahead: float in LEDGE_LOOKS:
		for py: float in probe_heights:
			var probe_start := Vector3(from.x, py, from.z)
			var probe_top := probe_start + fwd * ahead
			if not _cast(probe_start, probe_top).is_empty():
				continue
			var drop_len := py - (from.y + min_rise - 0.15)
			if drop_len <= 0.05:
				continue
			var down_hit := _cast(probe_top, probe_top + Vector3.DOWN * drop_len)
			if down_hit.is_empty():
				continue
			var n: Vector3 = down_hit.normal
			var delta_y: float = down_hit.position.y - from.y
			if n.y >= _floor_cos() and delta_y >= min_rise and delta_y <= max_rise:
				var cand := _validate_landing(down_hit.position, n, down_hit.collider, fwd, from_climb)
				if not cand.is_empty():
					return _begin_mantle(cand)
			break
	return false


func _resolve_landing_spot(lip_pos: Vector3, fwd: Vector3, inward: float, min_rise: float, max_rise: float, from_climb: bool) -> Dictionary:
	var from := _player.global_position
	var lift := lip_pos + Vector3.UP * 0.55
	var target_top := lift + fwd * inward
	if inward > 0.02 and not _cast(lift, target_top).is_empty():
		return {}
	var down := _cast(target_top, target_top + Vector3.DOWN * 1.15)
	if down.is_empty():
		return {}
	var n: Vector3 = down.normal
	var pos: Vector3 = down.position
	var delta_y := pos.y - from.y
	if n.y < _floor_cos() or delta_y < min_rise or delta_y > max_rise:
		return {}
	return _validate_landing(pos, n, down.collider, fwd, from_climb)


func _validate_landing(land_pos: Vector3, land_normal: Vector3, collider: Object, fwd: Vector3, from_climb: bool) -> Dictionary:
	var space := _player.get_world_3d().direct_space_state
	var slope_lift := CAPSULE_RADIUS * (1.0 / maxf(land_normal.y, 0.55) - 1.0)
	var fit_pos := Vector3.ZERO
	var fits := false
	for y_lift: float in [0.05, 0.16]:
		var test_feet := land_pos + Vector3.UP * (slope_lift + y_lift)
		_clearance_q.transform = Transform3D(Basis.IDENTITY, test_feet + Vector3.UP * (CAPSULE_HEIGHT * 0.5))
		_clearance_q.motion = Vector3.ZERO
		_clearance_q.margin = 0.0
		if space.intersect_shape(_clearance_q, 1).is_empty():
			fit_pos = test_feet
			fits = true
			break
	if not fits:
		return {}
	# Confirm full-height capsule clearance at the vault apex and head/chest corridor from start -> apex -> landing.
	var from := _player.global_position
	var rise := maxf(fit_pos.y - from.y, 0.0)
	var base_apex := (from.lerp(fit_pos, 0.2) + Vector3.UP * 0.05) if rise <= 0.15 else Vector3(from.x, fit_pos.y + 0.06, from.z)
	var out_dir := Vector3(_smooth_normal.x, 0.0, _smooth_normal.z) if from_climb else Vector3(-fwd.x, 0.0, -fwd.z)
	out_dir = out_dir.normalized() if out_dir.length_squared() > 0.0001 else Vector3.ZERO
	var head_y := CAPSULE_HEIGHT - CAPSULE_RADIUS
	var valid_apex := Vector3.ZERO
	var apex_ok := false
	for out_shift: float in [0.0, 0.14, 0.28]:
		var cand_apex := base_apex + out_dir * out_shift
		_clearance_q.transform = Transform3D(Basis.IDENTITY, cand_apex + Vector3.UP * (CAPSULE_HEIGHT * 0.5))
		_clearance_q.motion = Vector3.ZERO
		_clearance_q.margin = 0.0
		if not space.intersect_shape(_clearance_q, 1).is_empty():
			continue
		var start_head := from + Vector3.UP * head_y
		var apex_head := cand_apex + Vector3.UP * head_y
		var end_head := fit_pos + Vector3.UP * head_y
		if start_head.distance_to(apex_head) > 0.06:
			if not _line_check(start_head, apex_head, 0.28).is_empty():
				continue
		if apex_head.distance_to(end_head) > 0.06:
			if not _line_check(apex_head, end_head, 0.28).is_empty():
				continue
		var apex_chest := cand_apex + Vector3.UP * 0.90
		var end_chest := fit_pos + Vector3.UP * 0.90
		if apex_chest.distance_to(end_chest) > 0.06:
			if not _line_check(apex_chest, end_chest, 0.24).is_empty():
				continue
		valid_apex = cand_apex
		apex_ok = true
		break
	if not apex_ok:
		return {}
	return {"position": fit_pos, "apex": valid_apex, "collider": collider}


func _begin_mantle(cand: Dictionary) -> bool:
	var from := _player.global_position
	var end_pos: Vector3 = cand.position
	var rise := maxf(end_pos.y - from.y, 0.0)
	_mantle_from_climb = _player.state == Player.CLIMB
	_mantle_fallback_normal = _smooth_normal
	_mantle_active = true
	_mantle_to_climb = false
	_mantle_wall_hit = {}
	_mantle_start = from
	_mantle_end = end_pos
	if rise <= 0.15:
		_mantle_rise_frac = 0.15
		_mantle_apex = cand.get("apex", from.lerp(end_pos, 0.2) + Vector3.UP * 0.05)
		_mantle_duration = 0.16
	else:
		_mantle_rise_frac = 0.55
		_mantle_apex = cand.get("apex", Vector3(from.x, end_pos.y + 0.06, from.z))
		_mantle_duration = clampf(0.22 + rise * 0.07, 0.22, 0.34)
	_mantle_t = 0.0
	_mantle_stuck_t = 0.0
	_mantle_collider = cand.collider
	_mantle_point = end_pos
	if _mantle_collider != null and is_instance_valid(_mantle_collider) and _mantle_collider is RigidBody3D:
		_mantle_end_local = (_mantle_collider as RigidBody3D).to_local(end_pos)
	_wall = null
	_wall_hit = {}
	_tangent_vel = Vector3.ZERO
	_slide_vel = Vector2.ZERO
	_lost_wall_timer = 0.0
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_slide_down_feel = 0.0
	clear_prompts()
	var feel := _feel()
	if feel != null:
		feel.clear_channel(&"climb_bob")
		feel.clear_channel(&"climb_slide")
		feel.set_channel(&"climb_mantle", Vector3(0.0, -0.08, 0.0))
	_sync_shudder()
	_player.state = Player.WALK
	_player.velocity = Vector3.ZERO
	_player.peak_y = _player.global_position.y
	return true


func _mantle_position(t: float) -> Vector3:
	if t <= _mantle_rise_frac:
		var u := smoothstep(0.0, 1.0, clampf(t / maxf(_mantle_rise_frac, 0.01), 0.0, 1.0))
		return _mantle_start.lerp(_mantle_apex, u)
	var u := smoothstep(0.0, 1.0, clampf((t - _mantle_rise_frac) / maxf(1.0 - _mantle_rise_frac, 0.01), 0.0, 1.0))
	return _mantle_apex.lerp(_mantle_end, u)


func _try_edge_descend(intent: Dictionary) -> bool:
	if _player != null and (_player.held_toy != null or _player.can_hold_toy()):
		return false
	var cand := _find_edge_descend(intent)
	return _begin_descend(cand) if not cand.is_empty() else false


func _find_edge_descend(intent: Dictionary) -> Dictionary:
	if _player == null:
		return {}
	var from := _player.global_position
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	var dir := _forward_flat()
	if m.length() > 0.2:
		var wish := _player.global_basis * Vector3(m.x, 0.0, m.y)
		wish.y = 0.0
		if wish.length_squared() > 0.0001:
			dir = wish.normalized()
	for ahead: float in DESCEND_LOOKS:
		if not _line_check(from + Vector3.UP * 0.45, from + Vector3.UP * 0.45 + dir * ahead, 0.18).is_empty():
			break
		if not _line_check(from + Vector3.UP * 0.9, from + Vector3.UP * 0.9 + dir * ahead, 0.18).is_empty():
			break
		if not _line_check(from + Vector3.UP * 1.55, from + Vector3.UP * 1.55 + dir * ahead, 0.18).is_empty():
			break
		var over := from + dir * ahead + Vector3.UP * 0.35
		var down_hit := _cast(over, over + Vector3.DOWN * (DESCEND_DROP_MIN + 1.4))
		if not down_hit.is_empty():
			var dn: Vector3 = down_hit.normal
			var drop_y := from.y - (down_hit.position as Vector3).y
			if dn.y >= _floor_cos() and drop_y <= DESCEND_DROP_MIN:
				continue
		for depth: float in DESCEND_WALL_DEPTHS:
			var probe_from := from + dir * ahead - Vector3.UP * depth
			var probe_to := probe_from - dir * (ahead + 0.55)
			for r: float in DESCEND_WALL_RADII:
				var hit := _line_check(probe_from, probe_to, r)
				if hit.is_empty():
					continue
				var n: Vector3 = hit.normal
				if n.y >= _floor_cos() or n.y < OVERHANG_MIN_Y:
					continue
				var cand := _validate_descend(from, hit)
				if not cand.is_empty():
					return cand
		if not down_hit.is_empty():
			var dn: Vector3 = down_hit.normal
			var drop_y := from.y - (down_hit.position as Vector3).y
			if dn.y < _floor_cos() and dn.y >= OVERHANG_MIN_Y and drop_y >= 0.35:
				var cand := _validate_descend(from, down_hit)
				if not cand.is_empty():
					return cand
	return {}


func _validate_descend(from: Vector3, hit: Dictionary) -> Dictionary:
	var n: Vector3 = (hit.normal as Vector3).normalized()
	var pos: Vector3 = hit.position
	var target_feet := pos + n * _target_standoff(n) - Vector3.UP * CHEST
	if from.y - target_feet.y < 0.45:
		return {}
	var space := _player.get_world_3d().direct_space_state
	_clearance_q.transform = Transform3D(Basis.IDENTITY, target_feet + Vector3.UP * (CAPSULE_HEIGHT * 0.5))
	_clearance_q.motion = Vector3.ZERO
	_clearance_q.margin = 0.0
	if not space.intersect_shape(_clearance_q, 1).is_empty():
		return {}
	var apex := Vector3(target_feet.x, maxf(from.y + 0.04, target_feet.y + 0.25), target_feet.z)
	if not _line_check(from + Vector3.UP * 0.45, apex + Vector3.UP * 0.45, 0.18).is_empty():
		return {}
	if not _line_check(from + Vector3.UP * 1.1, apex + Vector3.UP * 1.1, 0.18).is_empty():
		return {}
	if not _line_check(apex + Vector3.UP * 1.0, target_feet + Vector3.UP * 1.0, 0.18).is_empty():
		return {}
	return {"end": target_feet, "apex": apex, "hit": hit.duplicate()}


func _begin_descend(cand: Dictionary) -> bool:
	var hit: Dictionary = cand.hit
	var start_pos := _player.global_position
	var apex_pos: Vector3 = cand.apex
	var end_pos: Vector3 = cand.end
	var horiz_dist := Vector2(apex_pos.x - start_pos.x, apex_pos.z - start_pos.z).length()
	var drop_dist := maxf(apex_pos.y - end_pos.y, 0.0)
	var t1 := maxf(DESCEND_DURATION * DESCEND_RISE_FRAC, horiz_dist / 7.5)
	var t2 := maxf(DESCEND_DURATION * (1.0 - DESCEND_RISE_FRAC), drop_dist / 7.5)
	_mantle_active = true
	_mantle_to_climb = true
	_mantle_from_climb = false
	_mantle_fallback_normal = Vector3.ZERO
	_mantle_wall_hit = hit
	_mantle_start = start_pos
	_mantle_apex = apex_pos
	_mantle_end = end_pos
	_mantle_duration = t1 + t2
	_mantle_rise_frac = t1 / maxf(_mantle_duration, 0.01)
	_mantle_t = 0.0
	_mantle_stuck_t = 0.0
	_mantle_collider = hit.get("collider")
	_mantle_point = end_pos
	if _mantle_collider != null and is_instance_valid(_mantle_collider) and _mantle_collider is RigidBody3D:
		var body := _mantle_collider as RigidBody3D
		_mantle_end_local = body.to_local(end_pos)
		_mantle_wall_local_pos = body.to_local(hit.position as Vector3)
		_mantle_wall_local_normal = (body.global_basis.inverse() * (hit.normal as Vector3)).normalized()
	_drop_armed = false
	_jump_armed = false
	_wall = null
	_wall_hit = {}
	_tangent_vel = Vector3.ZERO
	_slide_vel = Vector2.ZERO
	_lost_wall_timer = 0.0
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_slide_down_feel = 0.0
	clear_prompts()
	var feel := _feel()
	if feel != null:
		feel.clear_channel(&"climb_bob")
		feel.clear_channel(&"climb_slide")
		feel.set_channel(&"climb_mantle", Vector3(0.0, -0.05, 0.0))
	_sync_shudder()
	_player.state = Player.WALK
	_player.velocity = Vector3.ZERO
	_player.peak_y = _player.global_position.y
	return true


func _carry(collider: Object, point: Vector3) -> Vector3:
	if collider == null or not is_instance_valid(collider):
		return Vector3.ZERO
	var body := collider as RigidBody3D
	if body == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(body.get_rid())
	return s.get_velocity_at_local_position(point - body.global_position) if s else Vector3.ZERO
