extends SceneTree
## Focused headless verification inside flat_room = true for:
##   1. PEAK climbing tuning: vertical climb max height in 7.5..10.5 m, idle hang drains grip,
##      OVERHANG_MIN_Y == -0.70, overhang drain > 2.2x vertical drain, and Injury (health = 30)
##      never reduces max climb.grip (== 1.0).
##   2. Review Focus #2: solid-wall E occlusion vs. 0.40 m peek-slot Magnet chest heist.
##   3. Review Focus #3: 1-voxel splinter survival on C++ < 0.10 cross-section collapse for
##      STILT_PLATFORM and FELLING_MAST while an unregistered 16x16x16 m floating block stays intact.
## Run with: godot --headless --path . --script res://tests/verify_peak_climb_and_collapse.gd

const PLAYER_SCENE := preload("res://game/player/player.tscn")
const PICKUP_SCENE := preload("res://game/world/pickup.tscn")

var _failures: Array[String] = []
var _checks := 0
var _started := false
var _city: CityWorld
var _player: Player


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _run_all() -> void:
	var city_scene := load("res://game/world/city_world.tscn") as PackedScene
	_check(city_scene != null, "Failed to load res://game/world/city_world.tscn")
	if city_scene == null:
		_finish()
		return

	var viewer := VoxelViewer.new()
	viewer.view_distance = 128.0
	root.add_child(viewer)

	_city = city_scene.instantiate() as CityWorld
	_city.flat_room = true
	root.add_child(_city)
	await _city.ready_to_play
	await physics_frame
	await physics_frame

	await _test_peak_climbing()
	await _test_solid_wall_and_peek_slot_magnet_heist()
	await _test_electrified_grate_center_gap()
	await _test_splinter_collapse_and_floating_block()

	if is_instance_valid(_player):
		_player.free()
	if is_instance_valid(_city):
		_city.free()
	if is_instance_valid(viewer):
		viewer.free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL CHECKS PASSED (%d assertions)" % _checks)
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("  [FAIL] " + msg)


func _spawn_player(pos: Vector3, look_target: Vector3) -> Player:
	if is_instance_valid(_player):
		_player.free()
	var p := PLAYER_SCENE.instantiate() as Player
	p.is_local = false
	p.city = _city
	p.position = pos
	root.add_child(p)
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


func _latch_wall(p: Player, wall_z: float, look_y_off := 1.2) -> bool:
	p.velocity = Vector3.ZERO
	p.climb.grip = 1.0
	p.look_at_point(Vector3(p.global_position.x, p.global_position.y + look_y_off, wall_z - 1.5))
	await _step(2, _idle_intent())
	for _attempt in 8:
		p.intent = {"move": Vector2(0.0, -1.0), "jump": true, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.CLIMB:
			return true
	return p.state == Player.CLIMB


func _test_peak_climbing() -> void:
	# Exact overhang limit constant check.
	_check(is_equal_approx(ClimbController.OVERHANG_MIN_Y, -0.70),
		"ClimbController.OVERHANG_MIN_Y expected -0.70, got %.3f" % ClimbController.OVERHANG_MIN_Y)

	# Build a 22 m tall dry vertical concrete wall facing +Z at z = -10.
	var wall_x := -18.0
	var wall_z := -10.0
	_city.world.build_box(Transform3D(Basis(), Vector3(wall_x, 11.0, wall_z - 1.0)), Vector3(4.0, 11.0, 1.0), Mat.CONCRETE, true)
	await _wait_area(AABB(Vector3(wall_x - 5.0, 0.0, wall_z - 3.0), Vector3(10.0, 22.0, 6.0)))

	# 1a. Dry vertical wall climb max height in 7.5 .. 10.5 m.
	var p := _spawn_player(Vector3(wall_x, 1.0, wall_z + 0.55), Vector3(wall_x, 2.2, wall_z - 1.5))
	await _step(4, _idle_intent())
	var latched := await _latch_wall(p, wall_z)
	_check(latched, "PEAK climb: player must latch onto dry vertical concrete wall")
	if latched:
		var start_y := p.global_position.y
		var max_y := start_y
		for _f in 420:
			p.intent = {"move": Vector2(0.0, -1.0), "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
			await physics_frame
			max_y = maxf(max_y, p.global_position.y)
			if p.state != Player.CLIMB:
				break
		var gained := max_y - start_y
		_check(gained >= 7.5 and gained <= 10.5,
			"PEAK climb: dry vertical wall climb max height expected 7.5..10.5 m, got %.2f m (start=%.2f max=%.2f)" % [
				gained, start_y, max_y])

	# 1b. Idle hanging drains grip (> 0).
	p.climb.release(0.0)
	p.global_position = Vector3(wall_x, 4.0, wall_z + 0.55)
	p.state = Player.WALK
	await _step(2, _idle_intent())
	latched = await _latch_wall(p, wall_z)
	_check(latched, "PEAK climb: player must latch for idle hang drain check")
	var vert_drain_rate := 0.0
	if latched:
		await _step(3, _idle_intent())
		var g_before := p.climb.grip
		await _step(60, _idle_intent())
		var g_after := p.climb.grip
		vert_drain_rate = g_before - g_after
		_check(vert_drain_rate > 0.0,
			"PEAK climb: idle hanging must drain grip (> 0), before=%.4f after=%.4f" % [g_before, g_after])

	# 1c. Overhang drain rate is > 2.2x vertical drain.
	# Build a sloped overhang static body (normal.y ~ -0.60, within OVERHANG_MIN_Y = -0.70).
	var oh_body := StaticBody3D.new()
	oh_body.collision_layer = 1
	oh_body.collision_mask = 0
	var oh_col := CollisionShape3D.new()
	var oh_box := BoxShape3D.new()
	oh_box.size = Vector3(8.0, 10.0, 1.0)
	oh_col.shape = oh_box
	oh_body.add_child(oh_col)
	oh_body.position = Vector3(-6.0, 5.0, wall_z - 0.5)
	# Rotating around X by +36.87 deg tilts +Z face normal to (0, -0.60, 0.80).
	oh_body.rotation_degrees = Vector3(36.87, 0.0, 0.0)
	root.add_child(oh_body)
	await physics_frame
	await physics_frame

	p.global_position = Vector3(-6.0, 4.0, wall_z + 0.55)
	p.state = Player.WALK
	p.climb.release(0.0)
	p.climb.grip = 1.0
	await _step(2, _idle_intent())
	var oh_latched := false
	for z_off: float in [0.2, 0.4, 0.7, 1.0, 1.3]:
		p.global_position = Vector3(-6.0, 4.0, wall_z + z_off)
		p.velocity = Vector3.ZERO
		p.look_at_point(Vector3(-6.0, 5.2, wall_z - 2.0))
		p.intent = {"move": Vector2(0.0, -1.0), "jump": true, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.CLIMB:
			oh_latched = true
			break
	_check(oh_latched, "PEAK climb: player must latch onto ~127 deg overhang (normal.y ~ -0.60)")
	if oh_latched and vert_drain_rate > 0.0:
		await _step(3, _idle_intent())
		var og_before := p.climb.grip
		await _step(60, _idle_intent())
		var og_after := p.climb.grip
		var oh_drain_rate := og_before - og_after
		var ratio := oh_drain_rate / vert_drain_rate
		_check(ratio > 2.2,
			"PEAK climb: overhang drain rate must be > 2.2x vertical drain (oh=%.4f vert=%.4f ratio=%.2fx)" % [
				oh_drain_rate, vert_drain_rate, ratio])
	oh_body.free()

	# 1d. Reducing player.health to 30.0 does NOT reduce max climb.grip (== 1.0).
	p.climb.release(0.0)
	p.global_position = Vector3(wall_x, 0.1, wall_z + 4.0)
	p.climb.grip = 0.2
	p.health = 30.0
	await _step(120, _idle_intent())
	_check(is_equal_approx(p.health, 30.0), "PEAK climb: health setup check expected 30.0, got %.1f" % p.health)
	_check(is_equal_approx(p.climb.grip, 1.0),
		"PEAK climb: reducing health to 30.0 must NOT reduce max climb.grip (got %.3f)" % p.climb.grip)


func _test_solid_wall_and_peek_slot_magnet_heist() -> void:
	# Build a 1.0 m solid Mat.STEEL wall at x = 10, z = -10 (z in [-10.5, -9.5]).
	var wx := 10.0
	var wz := -10.0
	_city.world.build_box(Transform3D(Basis(), Vector3(wx, 2.5, wz)), Vector3(3.5, 2.5, 0.5), Mat.STEEL, true)
	await _wait_area(AABB(Vector3(wx - 4.0, 0.0, wz - 3.0), Vector3(8.0, 6.0, 6.0)))

	var p := _spawn_player(Vector3(wx, 0.1, wz + 1.0), Vector3(wx, 1.2, wz - 2.0))
	var chest := PICKUP_SCENE.instantiate() as Pickup
	chest.what = &"relic"
	chest.value = &"intake"
	chest.city = _city
	chest.position = Vector3(wx, 0.05, wz - 1.6)
	root.add_child(chest)
	await physics_frame
	await physics_frame

	# Solid wall between player and chest: E interact MUST return null.
	_check(p.nearest_interactable() == null,
		"Review Focus #2: solid 1.0 m steel wall must occlude nearest_interactable() (returned %s)" % str(p.nearest_interactable()))

	# Cut a 0.40 m vertical peek-slot at x = wx (half-width 0.20 m), y in [0.1, 2.4].
	_city.world.dig_box(Transform3D(Basis(), Vector3(wx, 1.25, wz)), Vector3(0.20, 1.15, 0.75), 255, true)
	await _wait_area(AABB(Vector3(wx - 2.0, 0.0, wz - 2.0), Vector3(4.0, 3.0, 4.0)))
	await physics_frame
	await physics_frame

	# Place a frozen charged steel fragment directly in front of the 0.40 m peek-slot so Magnet
	# pulls the chest straight down the slot centerline (x = wx) without wall-flank bias.
	var mag_body := _city.bodies.spawn(Vector3(wx, 0.55, wz + 1.4), 0.5, Mat.STEEL)
	_check(mag_body != null, "Review Focus #2: failed to spawn charged steel magnet body")
	if mag_body != null:
		mag_body.freeze = true
		_city.world.add_element_sphere(mag_body.global_position, 1.2, {"charge": 1.0}, 2.0, 20.0)
	for _f in 90:
		await physics_frame
	if mag_body != null:
		_city.bodies.retire(mag_body)

	# Chest must stay behind/inside the wall slot (never clip through to player side wz + 0.55)
	# and be close enough with clear LOS through the 0.40 m peek-slot for E interact to return it.
	_check(chest.global_position.z <= wz + 0.55,
		"Review Focus #2: Magnet-pulled chest must not clip through 0.40 m peek-slot (chest.z=%.2f wall.z=%.2f)" % [
			chest.global_position.z, wz])
	_check(chest.global_position.z > wz - 1.5,
		"Review Focus #2: Magnet must pull chest closer to charged steel wall peek-slot (chest.z=%.2f start=%.2f)" % [
			chest.global_position.z, wz - 1.6])

	# Reposition player right outside the peek-slot peering straight through it.
	p.global_position = Vector3(wx, 0.05, wz + 0.95)
	p.look_at_point(chest.global_position + Vector3.UP * 0.45)
	await physics_frame
	await physics_frame
	var got := p.nearest_interactable()
	_check(got == chest,
		"Review Focus #2: player peeking through 0.40 m slot must be able to E-interact with Magnet-pulled chest (got=%s chest.pos=%s player.pos=%s)" % [
			str(got), str(chest.global_position), str(p.global_position)])

	chest.free()


func _test_electrified_grate_center_gap() -> void:
	var gx := 22.0
	var gz := -10.0
	var grate := ElectrifiedGrateHazard.new()
	grate.position = Vector3(gx, 0.0, gz)
	grate.setup(_city, &"test_grate_gap", Vector3.BACK, 0.0, false)
	root.add_child(grate)
	await physics_frame
	await physics_frame

	# 1. Dead-center E LOS passes straight through the open center gap (x = 0.0).
	var p := _spawn_player(Vector3(gx, 0.05, gz + 0.95), Vector3(gx, 0.8, gz - 1.5))
	var chest := PICKUP_SCENE.instantiate() as Pickup
	chest.what = &"relic"
	chest.value = &"intake"
	chest.city = _city
	chest.position = Vector3(gx, 0.05, gz - 0.85)
	root.add_child(chest)
	await physics_frame
	await physics_frame
	p.look_at_point(chest.global_position + Vector3.UP * 0.45)
	await physics_frame
	var got := p.nearest_interactable()
	_check(got == chest,
		"ElectrifiedGrateHazard: dead-center (x=0.0) gap must allow E LOS to chest behind grate (got=%s)" % str(got))
	chest.free()

	# 2. A SiphonSprayer projectile aimed through the center gap passes straight through
	#    Layer 1 & Layer 6 to detonate a PressureTankToy behind the grate.
	var blasts := [0]
	var on_exp := func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		blasts[0] = int(blasts[0]) + 1
	_city.world.exploded.connect(on_exp)

	var tank := PressureTankToy.new()
	tank.position = Vector3(gx, 0.35, gz - 1.6)
	tank.setup(_city, Vector3.FORWARD, false)
	tank.freeze = true
	root.add_child(tank)
	await physics_frame

	p.global_position = Vector3(gx, 0.05, gz + 1.4)
	p.look_at_point(tank.global_position + Vector3.UP * 0.5)
	p.sprayer.tank.fill(Mat.CHAR, {&"temperature": 700.0, &"fire_strength": 0.95}, 16)
	await physics_frame
	var fired := p.sprayer.spray_once()
	_check(fired, "ElectrifiedGrateHazard: SiphonSprayer must fire Fire shot through center gap")
	await _step(25, _idle_intent())
	_check(int(blasts[0]) >= 1 and (not is_instance_valid(tank) or tank.depleted),
		"ElectrifiedGrateHazard: SiphonSprayer shot through dead-center gap must hit & detonate PressureTankToy behind grate (blasts=%d)" % int(blasts[0]))
	_city.world.exploded.disconnect(on_exp)
	if is_instance_valid(tank):
		tank.free()
	grate.free()


func _test_splinter_collapse_and_floating_block() -> void:
	# Track detached fragments from terrain_detached signal.
	var detached: Array[Dictionary] = []
	var on_detached := func(frag: VoxelFragment, _edit_center: Vector3, cid: StringName) -> void:
		var body: RigidBody3D = _city.bodies.body_of(frag)
		detached.append({
			"cid": cid,
			"has_body": body != null,
			"ang_vel": body.angular_velocity if body != null else Vector3.ZERO,
		})
	_city.world.terrain_detached.connect(on_detached)

	# 3a. STILT_PLATFORM at (-12, 0, 12)
	var sp := Vector3(-12.0, 0.0, 12.0)
	for sx: float in [-2.1, 2.1]:
		for sz: float in [-2.1, 2.1]:
			_city.world.build_box(Transform3D(Basis(), sp + Vector3(sx, 4.0, sz)), Vector3(0.3, 4.5, 0.3), Mat.TIMBER, true)
	_city.world.build_box(Transform3D(Basis(), sp + Vector3(0.0, 8.9, 0.0)), Vector3(2.7, 0.4, 2.7), Mat.CONCRETE, true)
	var stilt_sup := AABB(sp + Vector3(-2.5, 0.0, -2.5), Vector3(5.0, 8.3, 5.0))
	var stilt_up := AABB(sp + Vector3(-2.8, 8.4, -2.8), Vector3(5.6, 1.2, 5.6))

	# 3b. FELLING_MAST at (0, 0, 14) with 2.0 x 2.0 m base (5x5 = 25 cells on 0.5 m grid) so 1 stray corner voxel = 4% (< 10%)
	var mp := Vector3(0.0, 0.0, 14.0)
	_city.world.build_box(Transform3D(Basis(), mp + Vector3(0.0, 1.2, 0.0)), Vector3(1.0, 1.2, 1.0), Mat.TIMBER, true)
	_city.world.build_box(Transform3D(Basis(), mp + Vector3(0.0, 7.2, 0.0)), Vector3(0.65, 4.8, 0.65), Mat.CONCRETE, true)
	_city.world.build_box(Transform3D(Basis(), mp + Vector3(0.0, 12.4, 0.0)), Vector3(1.5, 0.6, 1.5), Mat.CONCRETE, true)
	var mast_sup := AABB(mp + Vector3(-1.1, 0.0, -1.1), Vector3(2.2, 2.35, 2.2))
	var mast_up := AABB(mp + Vector3(-1.7, 2.4, -1.7), Vector3(3.4, 11.0, 3.4))

	# 3c. Large unregistered 16 x 16 x 16 m floating block at (24, 12, 16)
	var fp := Vector3(24.0, 12.0, 16.0)
	_city.world.build_box(Transform3D(Basis(), fp), Vector3(8.0, 8.0, 8.0), Mat.CONCRETE, true)

	await _wait_area(AABB(Vector3(-18.0, -1.0, 6.0), Vector3(52.0, 24.0, 20.0)))
	await physics_frame

	_city.world.register_collapsible(&"test_stilt", stilt_sup, stilt_up, 0.10)
	_city.world.register_collapsible(&"test_mast", mast_sup, mast_up, 0.10)

	# Dig ~92% of the STILT_PLATFORM support legs, leaving one stray corner voxel stub on the (+2.1, +2.1) leg.
	for sx: float in [-2.1, 2.1]:
		for sz: float in [-2.1, 2.1]:
			if sx > 0.0 and sz > 0.0:
				continue
			_city.world.dig_box(Transform3D(Basis(), sp + Vector3(sx, 2.5, sz)), Vector3(0.6, 1.5, 0.6), 255, true)
	# Trim the 4th leg down to a single ~0.25 m corner splinter stub inside support_aabb.
	_city.world.dig_box(Transform3D(Basis(), sp + Vector3(1.85, 2.5, 1.85)), Vector3(0.45, 1.5, 0.45), 255, true)
	var stilt_stub := sp + Vector3(2.25, 2.5, 2.25)

	# Dig 96% of the FELLING_MAST timber base, leaving literally 1 stray corner voxel at (x=+1.0, z=+1.0).
	_city.world.dig_box(Transform3D(Basis(), mp + Vector3(-0.25, 1.2, 0.0)), Vector3(0.95, 0.9, 1.25), 255, true)
	_city.world.dig_box(Transform3D(Basis(), mp + Vector3(0.9, 1.2, -0.25)), Vector3(0.45, 0.9, 0.95), 255, true)
	var mast_stub := mp + Vector3(1.0, 1.2, 1.0)

	await physics_frame
	await physics_frame

	var stilt_rec := {}
	var mast_rec := {}
	for rec in detached:
		if rec.cid == &"test_stilt":
			stilt_rec = rec
		elif rec.cid == &"test_mast":
			mast_rec = rec

	_check(not stilt_rec.is_empty(),
		"Review Focus #3: STILT_PLATFORM must fire terrain_detached on ~92%% cross-section loss (detached=%s)" % str(detached))
	if not stilt_rec.is_empty():
		_check(bool(stilt_rec.has_body),
			"Review Focus #3: STILT_PLATFORM collapse must spawn a falling VoxelFragment body in Bodies")
	_check(_city.world.get_density(stilt_stub) < 0.5,
		"Review Focus #3: STILT_PLATFORM stray corner splinter stub must be erased after collapse (density=%.2f)" % _city.world.get_density(stilt_stub))

	_check(not mast_rec.is_empty(),
		"Review Focus #3: FELLING_MAST must fire terrain_detached on ~92%% cross-section loss (detached=%s)" % str(detached))
	if not mast_rec.is_empty():
		_check(bool(mast_rec.has_body),
			"Review Focus #3: FELLING_MAST collapse must spawn a falling VoxelFragment body in Bodies")
		var av: Vector3 = mast_rec.ang_vel
		_check(av.length() > 0.1,
			"Review Focus #3: FELLING_MAST must receive non-zero angular topple velocity (got %s)" % str(av))
	_check(_city.world.get_density(mast_stub) < 0.5,
		"Review Focus #3: FELLING_MAST stray corner splinter stub must be erased after collapse (density=%.2f)" % _city.world.get_density(mast_stub))

	# Unregistered 16 x 16 x 16 m floating block must remain 100% intact.
	var intact := true
	for ox: float in [-6.0, 0.0, 6.0]:
		for oy: float in [-6.0, 0.0, 6.0]:
			for oz: float in [-6.0, 0.0, 6.0]:
				if _city.world.get_density(fp + Vector3(ox, oy, oz)) < 0.5:
					intact = false
	_check(intact, "Review Focus #3: unregistered 16x16x16 m floating block must remain 100%% intact")

	_city.world.terrain_detached.disconnect(on_detached)

	# 3d. Real C++ STILT_PLATFORM dimensions: intact legs must survive a 1-voxel nick,
	#     and a single-shot full-leg blast must collapse cleanly using captured baseline.
	var bdetached: Array[StringName] = []
	var on_bdet := func(_frag: VoxelFragment, _ec: Vector3, cid: StringName) -> void:
		bdetached.append(cid)
	_city.world.terrain_detached.connect(on_bdet)

	var bp := Vector3(-24.0, 0.0, 14.0)
	for sx: float in [-2.1, 2.1]:
		for sz: float in [-2.1, 2.1]:
			_city.world.build_box(Transform3D(Basis(), bp + Vector3(sx, 4.5, sz)), Vector3(0.3, 5.0, 0.3), Mat.TIMBER, true)
	_city.world.build_box(Transform3D(Basis(), bp + Vector3(0.0, 9.6, 0.0)), Vector3(2.7, 0.4, 2.7), Mat.CONCRETE, true)
	await _wait_area(AABB(bp + Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 12.0, 8.0)))
	await physics_frame

	var bstilt_sup := AABB(bp + Vector3(-2.4, 0.15, -2.4), Vector3(4.8, 9.0, 4.8))
	var bstilt_up := AABB(bp + Vector3(-2.75, 9.2, -2.75), Vector3(5.5, 0.9, 5.5))
	_city.world.register_collapsible(&"test_stilt_baseline", bstilt_sup, bstilt_up, 0.10)

	# Small 1-voxel nick on one single leg: intact stilt platform must SURVIVE.
	_city.world.dig_box(Transform3D(Basis(), bp + Vector3(-2.1, 2.0, -2.1)), Vector3(0.25, 0.25, 0.25), 255, true)
	await physics_frame
	_check(not bdetached.has(&"test_stilt_baseline"),
		"STILT_PLATFORM baseline check: 1-voxel nick on one leg must NOT collapse intact platform")

	# Single-shot blast / cut severing all 4 legs at once: baseline captured BEFORE edit -> COLLAPSES.
	_city.world.explode(bp + Vector3(0.0, 2.0, 0.0), 4.2, 255, 0.0)
	await physics_frame
	await physics_frame
	_check(bdetached.has(&"test_stilt_baseline"),
		"STILT_PLATFORM baseline check: single-shot full-leg blast must trigger collapse (got %s)" % str(bdetached))

	_city.world.terrain_detached.disconnect(on_bdet)


func _wait_area(box: AABB) -> void:
	for _i in 60:
		if _city.world.is_area_ready(box, true):
			break
		await process_frame
	await physics_frame
