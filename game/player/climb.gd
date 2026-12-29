class_name ClimbController
extends Node
## Sticky, surface-conforming climbing: probing, wall-tangent movement, lunges, grip and slip, mantling and camera feel.

const CLIMB_SPEED := 2.2
const CLIMB_DOWN_SPEED := 2.6
const CLIMB_ACCEL := 18.0
const STANDOFF := 0.45
const REACH := 0.85
const CHEST := 1.0
const UPPER := 1.55
const LOWER := 0.45
const WHISKER_X := 0.32
const NORMAL_SMOOTH := 16.0
const OVERHANG_MIN_Y := -0.35

const MANTLE_MAX := 1.6
const MANTLE_MIN := 0.3
const LEDGE_LOOKS: Array[float] = [0.55, 0.95, 1.35]
const MANTLE_CARRY_SPEED := 2.5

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
const MIN_LATCH_GRIP := 0.05
const MAX_LATCH_DOWN_PITCH := -0.85
const CATCH_FREE_SPEED := 4.0
const MAX_CATCH_SPEED := 13.5
const MAX_CATCH_COST := 0.35

const CLIMB_DRAIN := 0.11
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

var grip := 1.0
var slip_factor := 0.0
var cam_pos_offset := Vector3.ZERO
var cam_roll := 0.0
var cam_fov_offset := 0.0

var _player: Player
var _ray := PhysicsRayQueryParameters3D.new()
var _wall: Object
var _wall_point := Vector3.ZERO
var _wall_normal := Vector3.ZERO
var _wall_hit := {}
var _relatch_cd := 0.0
var _lunge_cd := 0.0
var _surf_cd := 0.0
var _tangent_vel := Vector3.ZERO
var _prev_jump := false
var _prev_sprint := false
var _prev_dive := false
var _jump_just := false
var _lunge_just := false
var _drop_just := false
var _jump_armed := true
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
var _mantle_duration := 0.3
var _mantle_t := 0.0
var _mantle_collider: Object
var _mantle_point := Vector3.ZERO
var _step_dist := 0.0
var _latch_dip := 0.0
var _lunge_feel := 0.0
var _fail_shudder := 0.0
var _shudder_time := 0.0


func setup(p: Player) -> void:
	_player = p
	_ray.exclude = [p.get_rid()]
	_ray.collision_mask = 1


func begin_frame(dt: float, intent: Dictionary) -> void:
	if _player == null:
		return
	var jump_now := bool(intent.get("jump", false))
	var sprint_now := bool(intent.get("sprint", false))
	var dive_now := bool(intent.get("dive", false))
	_jump_just = jump_now and not _prev_jump
	_lunge_just = sprint_now and not _prev_sprint
	_drop_just = dive_now and not _prev_dive
	if not jump_now:
		_jump_armed = true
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


func is_mantling() -> bool:
	return _mantle_active


func is_climbing() -> bool:
	return _player != null and _player.state == Player.CLIMB


func in_clutch() -> bool:
	return _clutch_timer > 0.0 and is_climbing()


func is_slipping() -> bool:
	return _slip_burst > 0.0 or (is_climbing() and slip_factor >= 0.9)


func wall_contact() -> Dictionary:
	if _wall != null and is_instance_valid(_wall):
		return {"collider": _wall, "position": _wall_point}
	return {}


func release(cooldown := RELATCH_CD) -> void:
	if _player == null:
		return
	var was_mantle := _mantle_active
	_mantle_active = false
	if _player.state == Player.CLIMB or was_mantle:
		_player.state = Player.WALK
	_wall = null
	_wall_hit = {}
	_tangent_vel = Vector3.ZERO
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_relatch_cd = cooldown
	_player.peak_y = _player.global_position.y


func reset_on_death() -> void:
	_mantle_active = false
	_wall = null
	_wall_hit = {}
	_wall_normal = Vector3.ZERO
	_tangent_vel = Vector3.ZERO
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_relatch_cd = 0.0
	cam_pos_offset = Vector3.ZERO
	cam_roll = 0.0
	cam_fov_offset = 0.0
	_step_dist = 0.0
	_latch_dip = 0.0
	_lunge_feel = 0.0
	_fail_shudder = 0.0
	_shudder_time = 0.0


func try_wall(intent: Dictionary, look_pitch: float, from_water: bool) -> bool:
	if _player == null or _relatch_cd > 0.0 or _player.city == null:
		return false
	if bool(intent.get("siphon", false)) or bool(intent.get("spray", false)):
		return false
	if look_pitch <= MAX_LATCH_DOWN_PITCH or grip <= MIN_LATCH_GRIP:
		return false
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	if m.y >= -0.35:
		return false
	var jump_now := bool(intent.get("jump", false))
	if not (_jump_just or (jump_now and (from_water or not _player.is_on_floor()))):
		return false
	var fwd := _forward_flat()
	if _try_mantle(MANTLE_MAX, fwd):
		return true
	var right := Vector3.UP.cross(-fwd)
	if right.length_squared() < 0.0001:
		right = _player.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var probe := _probe_wall(fwd, right, REACH)
	if not bool(probe.get("valid", false)):
		return false
	var enter_clutch := false
	var fall_speed := maxf(-_player.velocity.y, 0.0)
	if fall_speed > MAX_CATCH_SPEED:
		_fail_shudder = 0.18
		_relatch_cd = FAIL_CATCH_CD
		return false
	if fall_speed > CATCH_FREE_SPEED:
		var t := clampf((fall_speed - CATCH_FREE_SPEED) / (MAX_CATCH_SPEED - CATCH_FREE_SPEED), 0.0, 1.0)
		grip = maxf(grip - lerpf(0.0, MAX_CATCH_COST, t), 0.0)
		if grip <= 0.0:
			if _clutch_used:
				_fail_shudder = 0.18
				_relatch_cd = FAIL_CATCH_CD
				return false
			enter_clutch = true
	return _enter_climb(probe, enter_clutch)


func step_climb(dt: float, intent: Dictionary, wind_accel: Vector3, water_chest: float, water_head: float) -> void:
	if _player == null or _player.state != Player.CLIMB:
		return
	var m: Vector2 = intent.get("move", Vector2.ZERO)
	if water_head > 0.0:
		release(0.15)
		_player.state = Player.SWIM
		return
	if _drop_just:
		var drop_n := _wall_normal.normalized() if _wall_normal.length_squared() > 0.0001 else Vector3.ZERO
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
			var kick_n := _wall_normal.normalized() if _wall_normal.length_squared() > 0.0001 else Vector3.ZERO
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
	var into := _wall_into()
	var wall_right := _wall_right()
	var probe := _probe_wall(into, wall_right, REACH)
	if absf(m.x) > 0.2:
		var lead_miss := (m.x > 0.0 and not bool(probe.get("right_hit", false))) \
			or (m.x < 0.0 and not bool(probe.get("left_hit", false)))
		var trailing_hit := (m.x > 0.0 and (bool(probe.get("left_hit", false)) or bool(probe.get("center_hit", false)))) \
			or (m.x < 0.0 and (bool(probe.get("right_hit", false)) or bool(probe.get("center_hit", false))))
		if lead_miss and trailing_hit:
			var wrap := _try_corner_wrap(into, wall_right, m.x)
			if not wrap.is_empty():
				probe["valid"] = true
				probe["normal"] = wrap.normal
				probe["point"] = wrap.position
				probe["collider"] = wrap.collider
				probe["hit"] = wrap
	if not bool(probe.get("valid", false)):
		if _try_mantle(CHEST + MANTLE_MAX, into):
			return
		var was_lunge := _lunge_timer > 0.0
		var prev_vel := _player.velocity
		release(0.15)
		_player.velocity = prev_vel.limit_length(6.0) if was_lunge else Vector3.ZERO
		return
	var probe_normal: Vector3 = probe.get("normal", Vector3.ZERO)
	if probe_normal.y >= cos(_player.floor_max_angle):
		release(0.15)
		_player.velocity = into * 2.0 + Vector3.UP * 1.5
		return
	_adopt_wall(probe, dt)
	wall_right = _wall_right()
	var wall_up := _wall_normal.cross(wall_right)
	if wall_up.length_squared() < 0.0001:
		wall_up = Vector3.UP
	wall_up = wall_up.normalized()
	into = _wall_into()
	var lunge_up := _lunge_timer > 0.0 and _lunge_dir.dot(wall_up) > 0.1
	if (m.y < -0.25 or lunge_up) and not bool(probe.get("upper_hit", false)) and bool(probe.get("center_hit", false)):
		if _try_mantle(CHEST + MANTLE_MAX, into):
			return
	if _surf_cd <= 0.0:
		_surf_cd = SURF_INTERVAL
		var surf_hit: Dictionary = probe.get("hit", {})
		if not surf_hit.is_empty():
			slip_factor = _read_slip(surf_hit)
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
	_tangent_vel -= _wall_normal * _tangent_vel.dot(_wall_normal)
	if _wall_normal.y < OVERHANG_MIN_Y + 0.05:
		var up_comp := _tangent_vel.dot(wall_up)
		if up_comp > 0.0:
			_tangent_vel -= wall_up * up_comp
	var moving := _tangent_vel.length() > 0.15
	var slide_vel := Vector3.ZERO
	if slip_factor >= 0.9:
		slide_vel -= wall_up * GLASS_SLIDE_SPEED
		grip = maxf(grip - GLASS_DRAIN * dt, 0.0)
	elif slip_factor >= 0.35:
		if moving:
			_slip_timer -= dt
			if _slip_timer <= 0.0:
				_slip_burst = SLIP_BURST_TIME
				_slip_timer = _slip_interval()
			grip = maxf(grip - CLIMB_DRAIN * (1.0 + 1.4 * slip_factor) * dt, 0.0)
		if _slip_burst > 0.0:
			_slip_burst = maxf(_slip_burst - dt, 0.0)
			slide_vel -= wall_up * SLIP_BURST_SPEED
		if slip_factor >= 0.65 and not moving:
			slide_vel -= wall_up * IDLE_SLIDE_SPEED
	else:
		if moving:
			grip = maxf(grip - CLIMB_DRAIN * dt, 0.0)
	var wind_len := wind_accel.length()
	var wind_drift := Vector3.ZERO
	if wind_len > 0.1:
		if wind_len >= WIND_STRIP_ACCEL:
			var fling := wind_accel * 0.35 + _wall_normal * 3.0
			var base := _tangent_vel
			release(EXHAUST_RELATCH_CD)
			_player.velocity = base + fling
			return
		grip = maxf(grip - (wind_len / WIND_DRAIN_SCALE) * dt, 0.0)
		var wind_t := wind_accel - _wall_normal * wind_accel.dot(_wall_normal)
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
	var center := _player.global_position + Vector3.UP * CHEST
	var dist := (center - _wall_point).dot(_wall_normal)
	var standoff_vel := (dist - STANDOFF) * 10.0 * into
	var carry := _carry(_wall, _wall_point)
	var prev_pos := _player.global_position
	_player.velocity = _tangent_vel + slide_vel + clutch_slide + standoff_vel + wind_drift + carry
	_player.move_and_slide()
	_step_dist += _player.global_position.distance_to(prev_pos)
	var max_y := cos(_player.floor_max_angle)
	for i in _player.get_slide_collision_count():
		var col := _player.get_slide_collision(i)
		var cn: Vector3 = col.get_normal()
		if cn.y < max_y and cn.y >= OVERHANG_MIN_Y and cn.dot(_wall_normal) < 0.85:
			_wall_normal = _wall_normal.slerp(cn, 0.35).normalized()
			_wall = col.get_collider()
			_wall_point = col.get_position()
			_surf_cd = 0.0
			break
	if m.y > 0.35 and _player.is_on_floor():
		release(0.15)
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


func step_mantle(dt: float, intent: Dictionary) -> void:
	if not _mantle_active or _player == null:
		return
	var old_t := _mantle_t
	var new_t := minf(_mantle_t + dt / maxf(_mantle_duration, 0.01), 1.0)
	var old_pos := _mantle_position(old_t)
	var new_pos := _mantle_position(new_t)
	var carry := _carry(_mantle_collider, _mantle_point) * dt
	var delta := (new_pos - old_pos) + carry
	var col := _player.move_and_collide(delta)
	if col != null and delta.length() > 0.0001 and col.get_travel().length() < delta.length() * 0.3:
		_mantle_active = false
		_player.state = Player.WALK
		_player.velocity = Vector3.ZERO
		_player.peak_y = _player.global_position.y
		return
	_mantle_t = new_t
	if _mantle_t >= 1.0:
		_mantle_active = false
		_player.state = Player.WALK
		_player.velocity = Vector3.ZERO
		_player.peak_y = _player.global_position.y
		var m: Vector2 = intent.get("move", Vector2.ZERO)
		if m.y < -0.25:
			_player.velocity = _forward_flat() * MANTLE_CARRY_SPEED


func step_camera_feel(dt: float) -> void:
	if _player == null:
		return
	var climb_moving := is_climbing() and _tangent_vel.length() > 0.15
	var bob_pos := Vector3.ZERO
	var bob_roll := 0.0
	if climb_moving:
		var ph := _step_dist / 0.55 * PI
		bob_pos.x = sin(ph) * 0.022
		bob_pos.y = sin(ph * 2.0) * 0.032
		bob_roll = sin(ph) * deg_to_rad(1.5)
	_latch_dip = lerpf(_latch_dip, 0.0, 1.0 - exp(-10.0 * dt))
	_lunge_feel = maxf(_lunge_feel - dt / LUNGE_DURATION, 0.0)
	var lunge_pos := Vector3.UP * 0.04 * _lunge_feel
	var fov_target := 4.5 * _lunge_feel
	var mantle_pos := Vector3.ZERO
	if _mantle_active:
		mantle_pos.y = -0.08 * (1.0 - smoothstep(0.0, 0.6, clampf(_mantle_t, 0.0, 1.0)))
	var shudder_pos := Vector3.ZERO
	var shudder_roll := 0.0
	if _slip_burst > 0.0 or in_clutch() or _fail_shudder > 0.0:
		_shudder_time += dt
		shudder_pos = Vector3(sin(_shudder_time * 48.0) * 0.015, cos(_shudder_time * 37.0) * 0.015, 0.0)
		shudder_roll = sin(_shudder_time * 41.0) * deg_to_rad(1.2)
		if _fail_shudder > 0.0:
			shudder_pos.y -= absf(sin(_shudder_time * 52.0)) * 0.02
	_fail_shudder = maxf(_fail_shudder - dt, 0.0)
	var target_pos := bob_pos + lunge_pos + mantle_pos + shudder_pos + Vector3(0.0, _latch_dip, 0.0)
	var target_roll := bob_roll + shudder_roll
	var k := 1.0 - exp(-14.0 * dt)
	cam_pos_offset = cam_pos_offset.lerp(target_pos, k)
	cam_roll = lerpf(cam_roll, target_roll, k)
	cam_fov_offset = lerpf(cam_fov_offset, fov_target, k)
	if not is_climbing() and not _mantle_active \
			and cam_pos_offset.length_squared() < 0.0000001 \
			and absf(cam_roll) < 0.00001 and absf(cam_fov_offset) < 0.001:
		cam_pos_offset = Vector3.ZERO
		cam_roll = 0.0
		cam_fov_offset = 0.0


func _enter_climb(probe: Dictionary, enter_clutch: bool) -> bool:
	_player.state = Player.CLIMB
	_player.velocity = Vector3.ZERO
	_player.peak_y = _player.global_position.y
	_tangent_vel = Vector3.ZERO
	_wall = probe.get("collider")
	_wall_point = probe.get("point", _player.global_position)
	_wall_hit = probe.get("hit", {})
	_wall_normal = (probe.get("normal", Vector3.ZERO) as Vector3).normalized()
	_jump_armed = false
	_latch_dip = -0.055
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	_surf_cd = 0.0
	_step_dist = 0.0
	slip_factor = _read_slip(_wall_hit)
	_slip_timer = _slip_interval()
	if enter_clutch:
		_start_clutch()
	return true


func _start_clutch() -> void:
	if _clutch_used:
		return
	if _clutch_timer <= 0.0:
		_clutch_timer = CLUTCH_DURATION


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


func _wall_into() -> Vector3:
	var into := Vector3(-_wall_normal.x, 0.0, -_wall_normal.z)
	return into.normalized() if into.length_squared() > 0.0001 else _forward_flat()


func _wall_right() -> Vector3:
	var r := Vector3.UP.cross(_wall_normal)
	if r.length_squared() < 0.0001:
		r = _player.global_basis.x
		r.y = 0.0
	return r.normalized() if r.length_squared() > 0.0001 else Vector3.RIGHT


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return _player.get_world_3d().direct_space_state.intersect_ray(_ray)


func _is_climbable(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	return n.y < cos(_player.floor_max_angle) and n.y >= OVERHANG_MIN_Y


func _probe_wall(into: Vector3, right: Vector3, reach: float) -> Dictionary:
	var origin := _player.global_position
	var ray_len := reach + 0.35
	var total := Vector3.ZERO
	var weight := 0.0
	var center_hit := {}
	var first_hit := {}
	var center_ok := false
	var upper_ok := false
	var left_ok := false
	var right_ok := false
	for i in 5:
		var height := CHEST
		var side := 0.0
		var w := 1.0
		if i == 1:
			height = UPPER
		elif i == 2:
			height = LOWER
		elif i == 3:
			side = -WHISKER_X
		elif i == 4:
			side = WHISKER_X
		else:
			w = 2.0
		var from := origin + Vector3.UP * height + right * side
		var hit := _cast(from, from + into * ray_len)
		if not _is_climbable(hit):
			continue
		var hn: Vector3 = hit.normal
		total += hn * w
		weight += w
		if first_hit.is_empty():
			first_hit = hit
		if i == 0:
			center_hit = hit
			center_ok = true
		elif i == 1:
			upper_ok = true
		elif i == 3:
			left_ok = true
		elif i == 4:
			right_ok = true
	if weight <= 0.0:
		return {"valid": false}
	var hit_ref: Dictionary = center_hit if not center_hit.is_empty() else first_hit
	var avg := total.normalized()
	return {
		"valid": true,
		"normal": avg,
		"point": hit_ref.position,
		"collider": hit_ref.collider,
		"hit": hit_ref,
		"upper_hit": upper_ok,
		"center_hit": center_ok,
		"left_hit": left_ok,
		"right_hit": right_ok,
	}


func _try_corner_wrap(into: Vector3, right: Vector3, move_x: float) -> Dictionary:
	if absf(move_x) <= 0.2:
		return {}
	var lead := right * signf(move_x)
	var from := _player.global_position + Vector3.UP * CHEST + lead * (WHISKER_X + 0.13) + into * 0.55
	var hit := _cast(from, from - lead * 0.75)
	if not _is_climbable(hit):
		return {}
	return hit


func _adopt_wall(probe: Dictionary, dt: float) -> void:
	_wall = probe.get("collider")
	_wall_point = probe.get("point", _wall_point)
	_wall_hit = probe.get("hit", {})
	var target: Vector3 = probe.get("normal", Vector3.ZERO)
	if target.length_squared() < 0.0001:
		return
	if _wall_normal.length_squared() < 0.0001:
		_wall_normal = target.normalized()
	else:
		var k := clampf(NORMAL_SMOOTH * dt, 0.0, 1.0)
		var blended := _wall_normal.slerp(target, k)
		_wall_normal = blended.normalized() if blended.length_squared() > 0.0001 else target.normalized()


func _try_mantle(limit: float, fwd: Vector3) -> bool:
	if _player == null:
		return false
	var from := _player.global_position
	var top := {}
	for ahead: float in LEDGE_LOOKS:
		var start := from + fwd * ahead + Vector3.UP * (limit + 0.3)
		var hit := _cast(start, start + Vector3.DOWN * (limit + 0.3))
		if hit.is_empty():
			continue
		var n: Vector3 = hit.normal
		var delta_y: float = hit.position.y - from.y
		if n.y >= cos(_player.floor_max_angle) and delta_y >= MANTLE_MIN and delta_y <= limit:
			top = hit
			break
	if top.is_empty():
		return false
	var top_pos: Vector3 = top.position
	var over := Vector3(top_pos.x - from.x, 0.0, top_pos.z - from.z)
	var up := Vector3.UP * (top_pos.y + 0.08 - from.y)
	if _player.test_move(_player.global_transform, up):
		return false
	if _player.test_move(_player.global_transform.translated(up), over):
		return false
	var over_dir := over.normalized() if over.length_squared() > 0.0001 else fwd
	var lean := minf(0.12, over.length() * 0.15)
	var rise := maxf(top_pos.y - from.y, 0.0)
	_mantle_active = true
	_mantle_start = from
	_mantle_apex = Vector3(from.x, top_pos.y + 0.08, from.z) + over_dir * lean
	_mantle_end = top_pos + Vector3.UP * 0.02
	_mantle_duration = clampf(0.24 + rise * 0.06, 0.26, 0.34)
	_mantle_t = 0.0
	_mantle_collider = top.collider
	_mantle_point = top_pos
	_wall = null
	_wall_hit = {}
	_tangent_vel = Vector3.ZERO
	_lunge_timer = 0.0
	_lunge_is_clutch = false
	_clutch_timer = 0.0
	_slip_burst = 0.0
	slip_factor = 0.0
	_player.state = Player.WALK
	_player.velocity = Vector3.ZERO
	_player.peak_y = _player.global_position.y
	return true


func _mantle_position(t: float) -> Vector3:
	if t <= 0.6:
		var u := smoothstep(0.0, 1.0, clampf(t / 0.6, 0.0, 1.0))
		return _mantle_start.lerp(_mantle_apex, u)
	var u := smoothstep(0.0, 1.0, clampf((t - 0.6) / 0.4, 0.0, 1.0))
	return _mantle_apex.lerp(_mantle_end, u)


func _carry(collider: Object, point: Vector3) -> Vector3:
	if collider == null or not is_instance_valid(collider):
		return Vector3.ZERO
	var body := collider as RigidBody3D
	if body == null:
		return Vector3.ZERO
	var s := PhysicsServer3D.body_get_direct_state(body.get_rid())
	return s.get_velocity_at_local_position(point - body.global_position) if s else Vector3.ZERO
