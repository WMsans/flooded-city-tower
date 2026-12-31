extends SceneTree
## Focused headless physics verification for ClimbController ceiling, overhang, lunge,
## low-headroom mantle, narrow mid-wall shelf, and normal mantle regression scenarios.
## Run with: godot --headless --path . --script res://tests/verify_climb_ceiling.gd

const PLAYER_SCENE := preload("res://game/player/player.tscn")

var _failures: Array[String] = []
var _checks := 0
var _started := false
var _arena: Node3D
var _player: Player
var _city: CityWorld


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _run_all() -> void:
	_city = CityWorld.new()
	_city.bodies = Bodies.new()
	_arena = Node3D.new()
	root.add_child(_arena)

	await _test_flat_ceiling_climb_up()
	await _test_flat_ceiling_lunge_up()
	await _test_sloped_overhang_lunge_up()
	await _test_low_headroom_ledge_climb_and_lunge()
	await _test_eave_over_walkable_ledge()
	await _test_narrow_midwall_shelf()
	await _test_diagonal_lunge_into_ceiling()
	await _test_open_ledge_mantle_regression()
	await _test_high_headroom_balcony_mantle_regression()
	await _test_mantle_stuck_recovers_to_climb()
	await _test_concave_ceiling_corner_climb_and_lunge()
	await _test_intentional_drop_kick_and_climb_down()

	_clear_arena()
	_city.bodies.free()
	_city.free()

	if _failures.is_empty():
		print("ALL CLIMB CEILING CHECKS PASSED (%d assertions)" % _checks)
		quit(0)
	else:
		printerr("CLIMB CEILING VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("  [FAIL] " + msg)


func _clear_arena() -> void:
	if _player != null and is_instance_valid(_player):
		_player.queue_free()
		_player = null
	for child in _arena.get_children():
		child.queue_free()


func _add_box(center: Vector3, size: Vector3, rot_deg := Vector3.ZERO) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.freeze = true
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	body.rotation_degrees = rot_deg
	_arena.add_child(body)
	return body


func _spawn_player(pos: Vector3, look_target: Vector3) -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.is_local = false
	p.city = _city
	p.position = pos
	_arena.add_child(p)
	p.active = true
	p.look_at_point(look_target)
	_player = p
	return p


func _idle_intent() -> Dictionary:
	return {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}


func _step(frames: int, intent: Dictionary) -> void:
	for _i in frames:
		_player.intent = intent.duplicate()
		await physics_frame


func _latch_onto_wall_ahead(p: Player, wall_z := 0.0) -> bool:
	p.position.z = wall_z + 0.55
	p.look_at_point(Vector3(p.position.x, p.position.y + 1.2, wall_z - 1.0))
	p.velocity = Vector3.ZERO
	p.climb.grip = 1.0
	await _step(2, _idle_intent())
	for _attempt in 6:
		p.intent = {"move": Vector2(0.0, -1.0), "jump": true, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.CLIMB:
			await _step(2, _idle_intent())
			return true
	return p.state == Player.CLIMB


func _test_flat_ceiling_climb_up() -> void:
	_clear_arena()
	await physics_frame
	# Floor at y=0, tall wall at z=0 (thickness 1m -> front face at z=0), ceiling slab at y=6.0 sticking out to z=3.0.
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(10, 12, 1.0))
	_add_box(Vector3(0, 6.5, 1.5), Vector3(10, 1.0, 3.0))
	var p := _spawn_player(Vector3(0, 3.4, 0.55), Vector3(0, 4.6, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "flat_ceiling_climb: player should latch onto vertical wall")
	if not latched:
		return
	var lost_grab := false
	for _i in 90:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state != Player.CLIMB:
			lost_grab = true
			break
	_check(not lost_grab, "flat_ceiling_climb: must stay in CLIMB when head hits flat ceiling (state=%d y=%.2f)" % [p.state, p.global_position.y])
	_check(p.global_position.y >= 3.8 and p.global_position.y <= 4.3, "flat_ceiling_climb: head should rest cleanly against ceiling at y=6.0 (feet=%.2f)" % p.global_position.y)
	# Verify player can still move sideways and down after hitting the ceiling.
	var x_before := p.global_position.x
	await _step(25, {"move": Vector2(1.0, 0.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false})
	_check(p.state == Player.CLIMB and p.global_position.x > x_before + 0.3,
		"flat_ceiling_climb: should still climb laterally under ceiling (state=%d dx=%.2f)" % [p.state, p.global_position.x - x_before])


func _test_flat_ceiling_lunge_up() -> void:
	_clear_arena()
	await physics_frame
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(10, 12, 1.0))
	_add_box(Vector3(0, 6.5, 1.5), Vector3(10, 1.0, 3.0))
	var p := _spawn_player(Vector3(0, 3.2, 0.55), Vector3(0, 4.4, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "flat_ceiling_lunge: player should latch onto vertical wall")
	if not latched:
		return
	var lost_grab := false
	for burst in 3:
		p.climb.grip = 1.0
		await _step(2, {"move": Vector2(0.0, -1.0), "jump": false, "sprint": true, "dive": false, "siphon": false, "spray": false})
		for _f in 25:
			p.climb.grip = 1.0
			p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
			await physics_frame
			if p.state != Player.CLIMB:
				lost_grab = true
				break
		if lost_grab:
			break
	_check(not lost_grab, "flat_ceiling_lunge: lunging up into flat ceiling must never lose grab (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_sloped_overhang_lunge_up() -> void:
	_clear_arena()
	await physics_frame
	# Vertical wall at z=0, plus an outward-sloped ceiling/overhang (35 deg from horizontal, normal.y ~ -0.82)
	# and another sloped bevel (50 deg from horizontal, normal.y ~ -0.64) directly above head.
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(10, 12, 1.0))
	# Tilted +35 deg around X: underside faces (+Z, -Y) so upward motion tries to slide outward (+Z)!
	_add_box(Vector3(0, 6.6, 1.2), Vector3(10, 0.8, 3.6), Vector3(-35.0, 0.0, 0.0))
	var p := _spawn_player(Vector3(0, 3.3, 0.55), Vector3(0, 4.5, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "sloped_overhang_lunge: player should latch onto vertical wall")
	if not latched:
		return
	var lost_grab := false
	for _burst in 3:
		p.climb.grip = 1.0
		await _step(2, {"move": Vector2(0.0, -1.0), "jump": false, "sprint": true, "dive": false, "siphon": false, "spray": false})
		for _f in 25:
			p.climb.grip = 1.0
			p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
			await physics_frame
			if p.state != Player.CLIMB:
				lost_grab = true
				break
		if lost_grab:
			break
	_check(not lost_grab, "sloped_overhang_lunge: lunging up into sloped overhang ceiling must never detach (state=%d y=%.2f z=%.2f)" % [p.state, p.global_position.y, p.global_position.z])


func _test_low_headroom_ledge_climb_and_lunge() -> void:
	_clear_arena()
	await physics_frame
	# Wall ends at y=6.0 (walkable top at y=6.0), ceiling sits at y=7.2 (only 1.2m headroom < 1.8m player).
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 3.0, -1.5), Vector3(10, 6.0, 3.0))
	_add_box(Vector3(0, 7.7, -0.5), Vector3(10, 1.0, 5.0))
	var p := _spawn_player(Vector3(0, 4.4, 0.55), Vector3(0, 5.4, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "low_headroom_ledge: player should latch onto wall")
	if not latched:
		return
	var lost_grab := false
	for _i in 60:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state != Player.CLIMB:
			lost_grab = true
			break
	_check(not lost_grab, "low_headroom_ledge: climbing up into low-headroom ledge must stay in CLIMB (state=%d y=%.2f)" % [p.state, p.global_position.y])
	if lost_grab:
		return
	# Now lunge straight up at the lip under the low ceiling!
	for _burst in 2:
		p.climb.grip = 1.0
		await _step(2, {"move": Vector2(0.0, -1.0), "jump": false, "sprint": true, "dive": false, "siphon": false, "spray": false})
		for _f in 25:
			p.climb.grip = 1.0
			p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
			await physics_frame
			if p.state != Player.CLIMB:
				lost_grab = true
				break
		if lost_grab:
			break
	_check(not lost_grab, "low_headroom_ledge: lunging up into low-headroom ledge must never fling off wall (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_eave_over_walkable_ledge() -> void:
	_clear_arena()
	await physics_frame
	# Wall ends at y=6.0 with open sky behind z < -0.1, BUT an overhanging eave sticks out OUTSIDE
	# the wall at y=7.1 (z = 0.0..1.4) directly blocking the climber's head from rising to apex (6.06 + 1.8 = 7.86)!
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 3.0, -1.5), Vector3(10, 6.0, 3.0))
	_add_box(Vector3(0, 7.5, 0.7), Vector3(10, 0.8, 1.4))
	var p := _spawn_player(Vector3(0, 4.4, 0.55), Vector3(0, 5.4, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "eave_over_ledge: player should latch onto wall")
	if not latched:
		return
	var fell := false
	for _i in 65:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": (_i == 20), "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.WALK and not p.climb.is_mantling() and not p.is_on_floor() and p.global_position.y < 4.0:
			fell = true
			break
	_check(not fell, "eave_over_ledge: must never abort mantle into freefall under exterior eave (state=%d y=%.2f)" % [p.state, p.global_position.y])
	_check(p.state == Player.CLIMB or (p.state == Player.WALK and p.global_position.y >= 5.9),
		"eave_over_ledge: must remain safely grabbed or atop ledge (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_narrow_midwall_shelf() -> void:
	_clear_arena()
	await physics_frame
	# Sheer 14m tall wall at z=0, with a tiny 0.20m protruding shelf at y=5.0 (unstandable, no room for 0.35m capsule).
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 7.0, -0.5), Vector3(10, 14.0, 1.0))
	_add_box(Vector3(0, 4.9, 0.10), Vector3(10, 0.2, 0.20))
	var p := _spawn_player(Vector3(0, 3.6, 0.55), Vector3(0, 4.8, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "narrow_shelf: player should latch onto sheer wall")
	if not latched:
		return
	var lost_grab := false
	for _i in 75:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state != Player.CLIMB:
			lost_grab = true
			break
	_check(not lost_grab, "narrow_shelf: climbing past tiny 20cm shelf must not detach (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_diagonal_lunge_into_ceiling() -> void:
	_clear_arena()
	await physics_frame
	_add_box(Vector3(0, -0.5, 0), Vector3(16, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(14, 12, 1.0))
	_add_box(Vector3(0, 6.5, 1.5), Vector3(14, 1.0, 3.0))
	var p := _spawn_player(Vector3(-2.0, 3.5, 0.55), Vector3(-2.0, 4.7, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "diag_lunge_ceiling: player should latch onto wall")
	if not latched:
		return
	var x_start := p.global_position.x
	var lost_grab := false
	p.climb.grip = 1.0
	await _step(2, {"move": Vector2(1.0, -1.0), "jump": false, "sprint": true, "dive": false, "siphon": false, "spray": false})
	for _f in 30:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(1.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state != Player.CLIMB:
			lost_grab = true
			break
	_check(not lost_grab, "diag_lunge_ceiling: diagonal lunge into ceiling must stay in CLIMB (state=%d)" % p.state)
	_check(p.global_position.x > x_start + 0.8, "diag_lunge_ceiling: diagonal lunge should still travel sideways (dx=%.2f)" % (p.global_position.x - x_start))


func _test_open_ledge_mantle_regression() -> void:
	_clear_arena()
	await physics_frame
	# Open walkable roof at y=6.0, no ceiling!
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 3.0, -2.0), Vector3(10, 6.0, 4.0))
	var p := _spawn_player(Vector3(0, 3.6, 0.55), Vector3(0, 4.8, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "open_mantle: player should latch onto wall")
	if not latched:
		return
	for _i in 120:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.WALK and not p.climb.is_mantling() and p.global_position.y >= 5.9:
			break
	await _step(10, _idle_intent())
	_check(p.state == Player.WALK and p.global_position.y >= 5.9 and p.is_on_floor(),
		"open_mantle: climbing up open ledge must still mantle cleanly onto roof (state=%d y=%.2f floor=%s)" % [p.state, p.global_position.y, str(p.is_on_floor())])

	# Also test lunging up to an open ledge!
	p.position = Vector3(0, 3.6, 0.55)
	latched = await _latch_onto_wall_ahead(p)
	_check(latched, "open_mantle_lunge: player should latch onto wall")
	if not latched:
		return
	p.climb.grip = 1.0
	await _step(2, {"move": Vector2(0.0, -1.0), "jump": false, "sprint": true, "dive": false, "siphon": false, "spray": false})
	for _i in 70:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.WALK and not p.climb.is_mantling() and p.global_position.y >= 5.9:
			break
	await _step(10, _idle_intent())
	_check(p.state == Player.WALK and p.global_position.y >= 5.9 and p.is_on_floor(),
		"open_mantle_lunge: lunging up to open ledge must still mantle cleanly (state=%d y=%.2f floor=%s)" % [p.state, p.global_position.y, str(p.is_on_floor())])


func _test_high_headroom_balcony_mantle_regression() -> void:
	_clear_arena()
	await physics_frame
	# Walkable balcony at y=6.0 with ample 2.4m headroom (ceiling underside at y=8.4).
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 3.0, -2.0), Vector3(10, 6.0, 4.0))
	_add_box(Vector3(0, 8.9, -2.0), Vector3(10, 1.0, 4.0))
	var p := _spawn_player(Vector3(0, 3.6, 0.55), Vector3(0, 4.8, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "balcony_mantle: player should latch onto wall")
	if not latched:
		return
	for _i in 120:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.WALK and not p.climb.is_mantling() and p.global_position.y >= 5.9:
			break
	await _step(10, _idle_intent())
	_check(p.state == Player.WALK and p.global_position.y >= 5.9 and p.is_on_floor(),
		"balcony_mantle: balcony with 2.4m headroom must still mantle cleanly (state=%d y=%.2f floor=%s)" % [p.state, p.global_position.y, str(p.is_on_floor())])


func _test_mantle_stuck_recovers_to_climb() -> void:
	_clear_arena()
	await physics_frame
	# Open ledge at y=6.0. Once mantle starts from CLIMB, spawn a dynamic blocker directly over the climber's head!
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 3.0, -2.0), Vector3(10, 6.0, 4.0))
	var p := _spawn_player(Vector3(0, 3.6, 0.55), Vector3(0, 4.8, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "mantle_stuck_recover: player should latch onto wall")
	if not latched:
		return
	var started_mantle := false
	for _i in 120:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.climb.is_mantling():
			started_mantle = true
			# Place an unexpected blocker right above the player's head mid-mantle!
			_add_box(Vector3(0, p.global_position.y + 1.85, 0.4), Vector3(6.0, 0.3, 2.5))
			break
	_check(started_mantle, "mantle_stuck_recover: mantle should trigger from CLIMB")
	if not started_mantle:
		return
	# Step past MANTLE_STUCK_LIMIT (0.14s ~ 9 frames) and verify we recover into CLIMB instead of falling!
	await _step(25, _idle_intent())
	_check(p.state == Player.CLIMB and not p.climb.is_mantling(),
		"mantle_stuck_recover: stuck mantle from CLIMB must recover into CLIMB instead of dropping (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_concave_ceiling_corner_climb_and_lunge() -> void:
	_clear_arena()
	await physics_frame
	# Wall at z=0, ceiling at y=6.0, plus an outer beam at y=5.55..6.0, z=0.28..1.2 so ANCHOR_RAY_OUT (0.42m)
	# is tight against overhead geometry when climbing/lunging up into the corner.
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(10, 12, 1.0))
	_add_box(Vector3(0, 6.3, 1.5), Vector3(10, 0.6, 3.0))
	_add_box(Vector3(0, 5.75, 0.9), Vector3(10, 0.5, 1.2))
	var p := _spawn_player(Vector3(0, 3.1, 0.55), Vector3(0, 4.3, -1.0))
	await physics_frame
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "concave_ceiling_corner: player should latch onto wall")
	if not latched:
		return
	var lost_grab := false
	for _i in 65:
		p.climb.grip = 1.0
		p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": (_i == 20 or _i == 45), "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state != Player.CLIMB:
			lost_grab = true
			break
	_check(not lost_grab, "concave_ceiling_corner: climbing/lunging into tight ceiling beam must stay in CLIMB (state=%d y=%.2f)" % [p.state, p.global_position.y])


func _test_intentional_drop_kick_and_climb_down() -> void:
	_clear_arena()
	await physics_frame
	_add_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12))
	_add_box(Vector3(0, 6.0, -0.5), Vector3(10, 12, 1.0))
	var p := _spawn_player(Vector3(0, 3.0, 0.55), Vector3(0, 4.2, -1.0))
	await physics_frame
	# 1. Clean drop with Ctrl
	var latched := await _latch_onto_wall_ahead(p)
	_check(latched, "controls_regression: latch before Ctrl drop")
	await _step(2, {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": true, "siphon": false, "spray": false})
	_check(p.state == Player.WALK, "controls_regression: Ctrl drop must exit CLIMB")
	# 2. Kick-off with Space
	await _step(20, _idle_intent())
	p.position = Vector3(0, 3.0, 0.55)
	latched = await _latch_onto_wall_ahead(p)
	_check(latched, "controls_regression: latch before Space kick-off")
	await _step(1, {"move": Vector2.ZERO, "jump": true, "sprint": false, "dive": false, "siphon": false, "spray": false})
	_check(p.state == Player.WALK and p.velocity.z > 4.0 and p.velocity.y > 4.0,
		"controls_regression: Space kick-off must launch off wall (state=%d vel=%s)" % [p.state, str(p.velocity)])
	# 3. Climb down onto floor with S
	await _step(20, _idle_intent())
	p.position = Vector3(0, 1.5, 0.55)
	latched = await _latch_onto_wall_ahead(p)
	_check(latched, "controls_regression: latch before climb down")
	for _i in 60:
		p.intent = {"move": Vector2(0.0, 1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.WALK:
			break
	_check(p.state == Player.WALK and p.is_on_floor(),
		"controls_regression: climbing down with S onto floor must exit to WALK (state=%d floor=%s)" % [p.state, str(p.is_on_floor())])
