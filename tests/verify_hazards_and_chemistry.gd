extends SceneTree
## Focused headless verification inside flat_room = true for all hazards, elemental toys,
## and Review Focus #5:
##   1. ThornVinesHazard: contact hurt + detach climb; Fire clears; Frost brittle + follow-up shatters.
##   2. LavaPoolHazard: contact Injury + exposure.heat; Water/Frost builds Mat.ROCK + erupts Geyser + clears.
##   3. ArcPylonHazard: shocks & knocks back uninsulated player; Mat.RUBBER grants 0 shock.
##   4. CryoVentHazard: chills player; solid voxel plug sets plugged == true and stops harm.
##   5. WindFanToy: WindCone pushes & strips climber; Fire/Frost sets wind_cone.carry.
##   6. Review Focus #5: HeavySteelCapToy carryable == false / magnetic == true; unheld lit BlazingBrazier
##      hurts player vs begin_hold() deals 0 self-damage; PressureTankToy inert under Frost & explodes under
##      Fire; BalanceBeamHazard tilts when solid voxels are sprayed onto one end.
## Run with: godot --headless --path . --script res://tests/verify_hazards_and_chemistry.gd

const PLAYER_SCENE := preload("res://game/player/player.tscn")
const BRAZIER_SCENE := preload("res://game/world/toys/blazing_brazier.tscn")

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

	await _test_thorn_vines()
	await _test_lava_pool()
	await _test_arc_pylon()
	await _test_cryo_vent()
	await _test_wind_fan()
	await _test_heavy_steel_cap()
	await _test_blazing_brazier_hold_safety()
	await _test_pressure_tank()
	await _test_balance_beam()
	await _test_suspended_load_overhang()
	await _test_brazier_and_spark_ignite_pressure_tank()
	await _test_heavy_steel_cap_on_sunken_pit()
	await _test_encased_pressure_tank()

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


func _spawn_player(pos: Vector3, look_target := Vector3.FORWARD) -> Player:
	if is_instance_valid(_player):
		_player.free()
	var p := PLAYER_SCENE.instantiate() as Player
	p.is_local = false
	p.city = _city
	p.position = pos
	root.add_child(p)
	p.active = true
	p.look_at_point(pos + look_target)
	_player = p
	return p


func _idle_intent() -> Dictionary:
	return {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}


func _step(frames: int, intent: Dictionary = {}) -> void:
	var it := _idle_intent() if intent.is_empty() else intent
	for _i in frames:
		if is_instance_valid(_player):
			_player.intent = it.duplicate()
		await physics_frame


func _fire_state() -> Dictionary:
	return {&"temperature": 700.0, &"fire_strength": 0.95}


func _frost_state() -> Dictionary:
	return {&"temperature": -40.0, &"frost": 1.0}


func _water_state() -> Dictionary:
	return {&"wetness": 1.0}


func _spawn_climb_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	wall.add_child(col)
	wall.position = pos
	root.add_child(wall)
	return wall


func _latch_wall(p: Player, look_dir: Vector3) -> bool:
	p.velocity = Vector3.ZERO
	p.climb.grip = 1.0
	p.look_at_point(p.global_position + Vector3.UP * 1.2 + look_dir.normalized() * 1.5)
	await _step(2, _idle_intent())
	for _attempt in 8:
		p.intent = {"move": Vector2(0.0, -1.0), "jump": true, "sprint": false, "dive": false, "siphon": false, "spray": false}
		await physics_frame
		if p.state == Player.CLIMB:
			return true
	return p.state == Player.CLIMB


func _test_thorn_vines() -> void:
	var base := Vector3(-16.0, 0.0, -16.0)
	var wall_z := base.z - 0.5
	var wall := _spawn_climb_wall(Vector3(base.x, 4.0, wall_z - 0.5), Vector3(6.0, 8.0, 1.0))
	await physics_frame
	await physics_frame

	var p := _spawn_player(Vector3(base.x, 0.8, wall_z + 0.55), Vector3.FORWARD)
	var latched := await _latch_wall(p, Vector3.FORWARD)
	_check(latched and p.climb._wall == wall,
		"ThornVinesHazard setup: player must latch onto real wall (latched=%s state=%d wall=%s)" % [
			str(latched), p.state, str(p.climb._wall)])
	await _step(6)
	_check(p.state == Player.CLIMB and p.climb._wall == wall,
		"ThornVinesHazard setup: player must remain stably in CLIMB before hazard spawns (state=%d wall=%s)" % [
			p.state, str(p.climb._wall)])

	# 1a. Contact hurts player & detaches climb.
	var vines := ThornVinesHazard.new()
	vines.position = Vector3(base.x, p.global_position.y + 0.4, wall_z)
	vines.setup(_city, &"test_vines_contact", Vector3.BACK, 0.0, false)
	root.add_child(vines)
	await _step(12)
	_check(p.health < Player.MAX_HEALTH,
		"ThornVinesHazard contact must hurt player (health=%.1f)" % p.health)
	_check(p.wounds.of(Wounds.POISON) > 0.0 and is_zero_approx(p.wounds.of(Wounds.FALL)),
		"ThornVinesHazard must deal POISON, not plain damage")
	_check(p.state != Player.CLIMB and p.climb._wall == null,
		"ThornVinesHazard contact must detach climb (state=%d wall=%s)" % [p.state, str(p.climb._wall)])

	# 1b. Fire shot clears it.
	var fire_cleared := [false]
	vines.cleared.connect(func(_id: StringName) -> void: fire_cleared[0] = true)
	vines.receive_shot(Mat.CHAR, _fire_state(), vines.global_position, Vector3.UP, Vector3.ZERO, true)
	for _f in 50:
		await physics_frame
		if bool(fire_cleared[0]) or not is_instance_valid(vines):
			break
	_check(bool(fire_cleared[0]), "ThornVinesHazard must clear after Fire shot")
	if is_instance_valid(vines):
		vines.free()
	wall.free()

	# 1c. Frost shot makes it brittle and follow-up shot shatters it.
	var vines2 := ThornVinesHazard.new()
	vines2.position = base + Vector3(6.0, 0.0, 0.0)
	vines2.setup(_city, &"test_vines_frost", Vector3.UP, 0.0, false)
	root.add_child(vines2)
	await physics_frame
	var frost_cleared := [false]
	vines2.cleared.connect(func(_id: StringName) -> void: frost_cleared[0] = true)
	vines2.receive_shot(Mat.ICE, _frost_state(), vines2.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(vines2.brittle and not bool(frost_cleared[0]),
		"ThornVinesHazard Frost shot must set brittle=true before shatter")
	vines2.receive_shot(Mat.RUBBLE, {}, vines2.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(bool(frost_cleared[0]),
		"ThornVinesHazard follow-up shot while brittle must shatter/clear it")
	if is_instance_valid(vines2):
		vines2.free()


func _test_lava_pool() -> void:
	var base := Vector3(-6.0, 0.0, -16.0)
	var lava := LavaPoolHazard.new()
	lava.position = base
	lava.setup(_city, &"test_lava", Vector3.UP, 0.0, false)
	root.add_child(lava)

	var p := _spawn_player(base + Vector3(0.0, 0.1, 0.0))
	await _step(25)
	_check(p.health < Player.MAX_HEALTH,
		"LavaPoolHazard contact must deal burn Injury (health=%.1f)" % p.health)
	_check(p.wounds.of(Wounds.BURN) > 0.0 and is_zero_approx(p.wounds.of(Wounds.FALL)),
		"LavaPoolHazard must deal BURN, not plain damage")
	_check(p.exposure.heat > 0.0,
		"LavaPoolHazard must raise exposure.heat (heat=%.3f)" % p.exposure.heat)

	# Water shot builds Mat.ROCK, erupts Geyser, and clears pool.
	Geyser.reset_cooldowns()
	var lava_cleared := [false]
	lava.cleared.connect(func(_id: StringName) -> void: lava_cleared[0] = true)
	var geysers_before := _count_geysers()
	lava.receive_shot(Mat.WATER, _water_state(), base, Vector3.UP, Vector3.ZERO, true)
	await physics_frame
	await physics_frame
	var geysers_after := _count_geysers()
	_check(bool(lava_cleared[0]), "LavaPoolHazard must clear after Water shot")
	_check(geysers_after > geysers_before,
		"LavaPoolHazard quench must erupt a Geyser (before=%d after=%d)" % [geysers_before, geysers_after])
	var hit := _city.world.raycast(base + Vector3.UP * 1.5, Vector3.DOWN, 2.0)
	var mat := int(hit.get("material", -1))
	_check(not hit.is_empty() and mat == Mat.ROCK,
		"LavaPoolHazard quench must build Mat.ROCK at pool (hit=%s mat=%d)" % [str(not hit.is_empty()), mat])
	if is_instance_valid(lava):
		lava.free()


func _test_arc_pylon() -> void:
	var base := Vector3(6.0, 0.0, -16.0)
	var pylon := ArcPylonHazard.new()
	pylon.position = base
	pylon.setup(_city, &"test_pylon", Vector3.UP, 0.0, false)
	root.add_child(pylon)

	# Uninsulated player within 3.5 m is shocked and knocked back.
	var p := _spawn_player(base + Vector3(2.0, 0.1, 0.0))
	var start_x := p.global_position.x
	await _step(25)
	_check(p.health < Player.MAX_HEALTH,
		"ArcPylonHazard must shock uninsulated player (health=%.1f)" % p.health)
	_check(p.wounds.of(Wounds.SHOCK) > 0.0 and is_zero_approx(p.wounds.of(Wounds.FALL)),
		"ArcPylonHazard must deal SHOCK, not plain damage")
	_check(p.global_position.x > start_x + 0.1 or p.velocity.x > 0.5,
		"ArcPylonHazard must knock back uninsulated player (dx=%.2f vx=%.2f)" % [
			p.global_position.x - start_x, p.velocity.x])

	# Player standing on Mat.RUBBER takes 0 shock.
	var rubber_spot := base + Vector3(-2.0, 0.0, 0.0)
	_city.world.build_box(Transform3D(Basis(), rubber_spot + Vector3(0.0, 0.5, 0.0)), Vector3(1.2, 0.5, 1.2), Mat.RUBBER, true)
	await _wait_area(AABB(rubber_spot - Vector3(2.0, 1.0, 2.0), Vector3(4.0, 3.0, 4.0)))
	p.global_position = rubber_spot + Vector3(0.0, 1.02, 0.0)
	p.velocity = Vector3.ZERO
	await _step(6)
	_reset_chem(p.chem)
	p.health = Player.MAX_HEALTH
	pylon._shock_cd.clear()
	await _step(35)
	_check(is_equal_approx(p.health, Player.MAX_HEALTH),
		"ArcPylonHazard must deal 0 shock to player standing on Mat.RUBBER (health=%.1f)" % p.health)
	pylon.free()


func _test_cryo_vent() -> void:
	var base := Vector3(16.0, 0.0, -16.0)
	var vent := CryoVentHazard.new()
	vent.position = base
	vent.setup(_city, &"test_cryo", Vector3.UP, 0.0, false)
	root.add_child(vent)

	var p := _spawn_player(base + Vector3(0.0, 1.5, 0.0))
	await _step(25)
	_check(p.exposure.cold > 0.0 and p.health < Player.MAX_HEALTH,
		"CryoVentHazard must chill & hurt player (cold=%.3f health=%.1f)" % [p.exposure.cold, p.health])
	_check(p.wounds.of(Wounds.FROST) > 0.0 and is_zero_approx(p.wounds.of(Wounds.FALL)),
		"CryoVentHazard must deal FROST, not plain damage")

	# Spray/build solid voxels directly in front of nozzle to plug it.
	_city.world.build_sphere(base + Vector3(0.0, 0.55, 0.0), 0.75, Mat.CONCRETE)
	await _wait_area(AABB(base - Vector3(2.0, 1.0, 2.0), Vector3(4.0, 3.0, 4.0)))
	await _step(25)
	_check(vent.plugged == true, "CryoVentHazard must set plugged == true when solid voxels cap nozzle")

	var hp_after_plug := p.health
	var cold_after_plug := p.exposure.cold
	await _step(35)
	_check(p.health >= hp_after_plug - 0.001 and p.exposure.cold <= cold_after_plug + 0.001,
		"Plugged CryoVentHazard must stop harming/chilling player (hp %.1f->%.1f cold %.3f->%.3f)" % [
			hp_after_plug, p.health, cold_after_plug, p.exposure.cold])
	vent.free()


func _test_wind_fan() -> void:
	var base := Vector3(-16.0, 0.0, -4.0)
	# Climbable wall parallel to the fan's -Z airstream (+X face at x = base.x - 0.5) so it never shelters.
	var wall_x := base.x - 0.5
	var wall := _spawn_climb_wall(Vector3(wall_x - 0.5, 4.0, base.z - 3.0), Vector3(1.0, 8.0, 8.0))
	await physics_frame
	await physics_frame

	# Latch player onto the wall 4.0 m downwind of the fan mouth (z = base.z - 0.45),
	# verifying FAN_STRENGTH = 4200.0 strips climbers across >= 4.0 m of the 12 m cone.
	var p := _spawn_player(Vector3(wall_x + 0.55, 0.8, base.z - 4.45), Vector3.LEFT)
	var latched := await _latch_wall(p, Vector3.LEFT)
	_check(latched and p.climb._wall == wall,
		"WindFanToy setup: player must latch onto real wall (latched=%s state=%d wall=%s)" % [
			str(latched), p.state, str(p.climb._wall)])
	await _step(6)
	_check(p.state == Player.CLIMB and p.climb._wall == wall,
		"WindFanToy setup: player must remain stably in CLIMB before fan starts (state=%d wall=%s)" % [
			p.state, str(p.climb._wall)])
	var start_z := p.global_position.z

	var fan := WindFanToy.new()
	fan.position = base
	fan.setup(_city, Vector3.FORWARD, false)
	fan.freeze = true
	root.add_child(fan)

	await _step(20)
	_check(p.state != Player.CLIMB and p.climb._wall == null,
		"WindFanToy WindCone must strip climber (state=%d wall=%s)" % [p.state, str(p.climb._wall)])
	_check(p.global_position.z < start_z - 0.15 or p.velocity.z < -0.5,
		"WindFanToy WindCone must push/fling player downwind (-Z) (start.z=%.2f end.z=%.2f vel.z=%.2f)" % [
			start_z, p.global_position.z, p.velocity.z])

	# Firing Fire into fan loads wind_cone.carry with temperature/fire_strength.
	fan.receive_shot(Mat.CHAR, _fire_state(), fan.global_position, Vector3.FORWARD, Vector3.ZERO, true)
	_check(not fan.wind_cone.carry.is_empty() and float(fan.wind_cone.carry.get("temperature", 0.0)) >= 250.0,
		"WindFanToy must set wind_cone.carry on Fire shot (got %s)" % str(fan.wind_cone.carry))

	# Firing Frost into fan updates wind_cone.carry with frost.
	fan.receive_shot(Mat.ICE, _frost_state(), fan.global_position, Vector3.FORWARD, Vector3.ZERO, true)
	_check(not fan.wind_cone.carry.is_empty() and float(fan.wind_cone.carry.get("frost", 0.0)) > 0.5,
		"WindFanToy must set wind_cone.carry on Frost shot (got %s)" % str(fan.wind_cone.carry))
	fan.free()
	wall.free()


func _test_heavy_steel_cap() -> void:
	var base := Vector3(-4.0, 0.0, -4.0)
	var cap := HeavySteelCapToy.new()
	cap.position = base + Vector3(0.0, 0.1, 0.0)
	cap.setup(_city, Vector3.FORWARD, false)
	root.add_child(cap)
	await _step(6)

	_check(cap.carryable == false and cap.magnetic == true,
		"HeavySteelCapToy must have carryable==false and magnetic==true (carry=%s mag=%s)" % [
			str(cap.carryable), str(cap.magnetic)])

	# Player aiming directly at cap: nearest_carryable_toy() must return null.
	var p := _spawn_player(base + Vector3(0.0, 0.1, 2.0))
	p.look_at_point(cap.global_position + Vector3.UP * 0.2)
	await physics_frame
	_check(p.nearest_carryable_toy() == null,
		"Review Focus #5: player.nearest_carryable_toy() must return null for HeavySteelCapToy")

	# Charged steel block 3.5 m away pulls HeavySteelCapToy via Magnet.
	var steel_pos := base + Vector3(-4.0, 1.0, 0.0)
	_city.world.build_box(Transform3D(Basis(), steel_pos), Vector3(1.0, 1.0, 1.0), Mat.STEEL, true)
	await _wait_area(AABB(steel_pos - Vector3(2.0, 2.0, 2.0), Vector3(4.0, 4.0, 4.0)))
	_city.world.add_element_sphere(steel_pos + Vector3(0.8, 0.0, 0.0), 1.5, {"charge": 1.0}, 1.0, 20.0)
	var start_x := cap.global_position.x
	await _step(75)
	_check(cap.global_position.x < start_x - 0.15,
		"Review Focus #5: Magnet must pull HeavySteelCapToy toward charged Steel (start.x=%.2f end.x=%.2f)" % [
			start_x, cap.global_position.x])
	cap.free()


func _test_blazing_brazier_hold_safety() -> void:
	var base := Vector3(8.0, 0.0, -4.0)
	var brazier := BRAZIER_SCENE.instantiate() as BlazingBrazier
	brazier.position = base + Vector3(0.0, 0.05, 0.0)
	root.add_child(brazier)
	brazier.setup(_city, Vector3.FORWARD, false)
	brazier.freeze = true
	await physics_frame

	# Standing directly on/at unheld lit BlazingBrazier hurts the player.
	var p := _spawn_player(base + Vector3(0.25, 0.05, 0.0))
	await _step(30)
	_check(p.health < Player.MAX_HEALTH,
		"Review Focus #5: unheld lit BlazingBrazier must hurt player on contact (health=%.1f)" % p.health)
	_check(p.wounds.of(Wounds.BURN) > 0.0 and is_zero_approx(p.wounds.of(Wounds.FALL)),
		"BlazingBrazier must deal BURN, not plain damage")

	# Holding the lit BlazingBrazier via begin_hold() deals 0 self-damage.
	p.health = Player.MAX_HEALTH
	_reset_chem(p.chem)
	p.global_position = base + Vector3(0.0, 0.05, 1.0)
	brazier.global_position = p.global_position + Vector3(0.0, 0.25, 0.0)
	brazier.begin_hold(p)
	await _step(35)
	_check(is_equal_approx(p.health, Player.MAX_HEALTH),
		"Review Focus #5: lit BlazingBrazier held via begin_hold() must deal 0 self-damage (health=%.1f)" % p.health)
	brazier.end_hold(Vector3.ZERO)
	brazier.free()


func _test_pressure_tank() -> void:
	var base := Vector3(18.0, 0.0, -4.0)
	var blasts := [0]
	var on_exp := func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		blasts[0] = int(blasts[0]) + 1
	_city.world.exploded.connect(on_exp)

	var tank := PressureTankToy.new()
	tank.position = base + Vector3(0.0, 0.05, 0.0)
	tank.setup(_city, Vector3.FORWARD, false)
	tank.freeze = true
	root.add_child(tank)
	await physics_frame

	# Frost shot stabilizes PressureTankToy so subsequent Fire stays inert.
	tank.receive_shot(Mat.ICE, _frost_state(), tank.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(tank.frosted_timer > 0.0, "PressureTankToy Frost shot must set frosted_timer > 0")
	tank.receive_shot(Mat.CHAR, _fire_state(), tank.global_position, Vector3.UP, Vector3.ZERO, true)
	await _step(6)
	_check(int(blasts[0]) == 0 and not tank.depleted,
		"PressureTankToy must stay inert under Fire while frosted (blasts=%d)" % int(blasts[0]))

	# Once thawed, Fire explodes immediately.
	tank.frosted_timer = 0.0
	tank.receive_shot(Mat.CHAR, _fire_state(), tank.global_position, Vector3.UP, Vector3.ZERO, true)
	await _step(6)
	var tank_gone := not is_instance_valid(tank) or tank.depleted
	_check(int(blasts[0]) == 1 and tank_gone,
		"PressureTankToy must explode under Fire when unfrosted (blasts=%d gone=%s)" % [
			int(blasts[0]), str(tank_gone)])

	_city.world.exploded.disconnect(on_exp)
	if is_instance_valid(tank):
		tank.free()


func _test_balance_beam() -> void:
	var base := Vector3(0.0, 0.0, 14.0)
	var beam := BalanceBeamHazard.new()
	beam.position = base
	beam.setup(_city, &"test_beam", Vector3.UP, 0.0, false)
	root.add_child(beam)
	await _wait_area(AABB(base - Vector3(6.0, 1.0, 4.0), Vector3(12.0, 20.0, 8.0)))
	await _step(12)

	_check(beam._plank_body != null and is_instance_valid(beam._plank_body),
		"BalanceBeamHazard must spawn a live Bodies VoxelFragment plank")
	if beam._plank_body != null:
		var frag := beam._plank_fragment
		var rot_before := beam._plank_body.rotation.z
		# Spray solid rock voxels onto one end (+X) of the VoxelFragment plank directly.
		frag.build_sphere(Vector3(2.4, 0.35, 0.0), 0.75, Mat.ROCK)
		beam._plank_body.sleeping = false
		await _step(60)
		var delta_tilt := absf(beam._plank_body.rotation.z - rot_before)
		_check(delta_tilt > deg_to_rad(3.0),
			"BalanceBeamHazard must tilt when solid voxels are added onto one end (delta=%.2f deg)" % rad_to_deg(delta_tilt))
	beam.free()


func _test_suspended_load_overhang() -> void:
	var base := Vector3(-16.0, 6.0, 14.0)
	var haz := SuspendedLoadHazard.new()
	haz.position = base
	haz.setup(_city, &"test_overhang_load", Vector3.DOWN, 0.0, false)
	root.add_child(haz)
	await physics_frame
	await physics_frame

	_check(haz._strut_visual != null and haz._strut_visual.position.y < 0.0,
		"SuspendedLoadHazard overhang strut must mount below origin.y (< 0.0), got %.3f" % (
			haz._strut_visual.position.y if haz._strut_visual != null else 999.0))
	_check(haz._crate != null and haz._crate.position.y < -1.0,
		"SuspendedLoadHazard overhang crate must hang below -1.0 m, got %.3f" % (
			haz._crate.position.y if haz._crate != null else 999.0))
	_check(haz._hit_col != null and haz._hit_col.position.y < 0.0,
		"SuspendedLoadHazard overhang HitBody must sit at the hanging strut (< 0.0), got %.3f" % (
			haz._hit_col.position.y if haz._hit_col != null else 999.0))

	var start_y := haz._crate.global_position.y
	haz.sever()
	await _step(25)
	_check(haz._crate.global_position.y < start_y - 0.5,
		"SuspendedLoadHazard overhang crate must drop downward when severed (start=%.2f end=%.2f)" % [
			start_y, haz._crate.global_position.y])
	haz.free()


func _test_brazier_and_spark_ignite_pressure_tank() -> void:
	# 1. BlazingBrazier proximity ignites unfrosted PressureTankToy
	var b_base := Vector3(16.0, 0.0, 14.0)
	var b_blasts := [0]
	var on_b := func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		b_blasts[0] = int(b_blasts[0]) + 1
	_city.world.exploded.connect(on_b)

	var brazier := BRAZIER_SCENE.instantiate() as BlazingBrazier
	brazier.position = b_base + Vector3(0.0, 0.05, 0.0)
	root.add_child(brazier)
	brazier.setup(_city, Vector3.FORWARD, false)
	brazier.freeze = true

	var btank := PressureTankToy.new()
	btank.position = b_base + Vector3(1.1, 0.05, 0.0)
	btank.setup(_city, Vector3.FORWARD, false)
	btank.freeze = true
	root.add_child(btank)
	await _step(45)
	_check(int(b_blasts[0]) >= 1 and (not is_instance_valid(btank) or btank.depleted),
		"BlazingBrazier proximity must ignite unfrosted PressureTankToy (blasts=%d)" % int(b_blasts[0]))
	_city.world.exploded.disconnect(on_b)
	if is_instance_valid(btank):
		btank.free()
	brazier.free()

	# 2. SparkBoxToy proximity ignites unfrosted PressureTankToy
	var s_base := Vector3(24.0, 0.0, 14.0)
	var s_blasts := [0]
	var on_s := func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		s_blasts[0] = int(s_blasts[0]) + 1
	_city.world.exploded.connect(on_s)

	var spark_scene := load("res://game/world/toys/spark_box_toy.tscn") as PackedScene
	var spark := spark_scene.instantiate() as SparkBoxToy
	spark.position = s_base + Vector3(0.0, 0.05, 0.0)
	root.add_child(spark)
	spark.setup(_city, Vector3.FORWARD, false)
	spark.freeze = true

	var stank := PressureTankToy.new()
	stank.position = s_base + Vector3(1.0, 0.05, 0.0)
	stank.setup(_city, Vector3.FORWARD, false)
	stank.freeze = true
	root.add_child(stank)
	await _step(45)
	_check(int(s_blasts[0]) >= 1 and (not is_instance_valid(stank) or stank.depleted),
		"SparkBoxToy proximity must ignite unfrosted PressureTankToy (blasts=%d)" % int(s_blasts[0]))
	_city.world.exploded.disconnect(on_s)
	if is_instance_valid(stank):
		stank.free()
	spark.free()


func _test_heavy_steel_cap_on_sunken_pit() -> void:
	# Reconstruct exact 2.0 x 2.0 m SUNKEN_CAPPED_PIT concrete rim atop flat_room floor (y = 0..4.5 m).
	var p_base := Vector3(-28.0, 0.0, -4.0)
	_city.world.build_box(Transform3D(Basis(), p_base + Vector3(0.0, 2.25, -1.75)), Vector3(2.5, 2.25, 0.75), Mat.CONCRETE, true)
	_city.world.build_box(Transform3D(Basis(), p_base + Vector3(0.0, 2.25, 1.75)), Vector3(2.5, 2.25, 0.75), Mat.CONCRETE, true)
	_city.world.build_box(Transform3D(Basis(), p_base + Vector3(-1.75, 2.25, 0.0)), Vector3(0.75, 2.25, 1.0), Mat.CONCRETE, true)
	_city.world.build_box(Transform3D(Basis(), p_base + Vector3(1.75, 2.25, 0.0)), Vector3(0.75, 2.25, 1.0), Mat.CONCRETE, true)
	_city.world.dig_box(Transform3D(Basis(), p_base + Vector3(0.0, 2.25, 0.0)), Vector3(1.0, 2.5, 1.0), 255, true)
	await _wait_area(AABB(p_base - Vector3(3.5, 1.0, 3.5), Vector3(7.0, 7.0, 7.0)))

	var cap := HeavySteelCapToy.new()
	cap.position = p_base + Vector3(0.0, 4.64, 0.0)
	cap.setup(_city, Vector3.FORWARD, false)
	root.add_child(cap)
	await _step(60)
	_check(cap.global_position.y >= 4.2,
		"HeavySteelCapToy must stay resting atop 2.0 x 2.0 m SUNKEN_CAPPED_PIT rim (y=%.2f, expected >= 4.2)" % cap.global_position.y)
	cap.free()


func _test_encased_pressure_tank() -> void:
	var e_base := Vector3(28.0, 2.0, -16.0)
	_city.world.build_box(Transform3D(Basis(), e_base + Vector3(0.0, 1.15, 0.0)), Vector3(1.4, 1.65, 1.4), Mat.ICE, true)
	await _wait_area(AABB(e_base - Vector3(3.0, 2.0, 3.0), Vector3(6.0, 6.0, 6.0)))

	var blasts := [0]
	var on_e := func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		blasts[0] = int(blasts[0]) + 1
	_city.world.exploded.connect(on_e)

	var tank := PressureTankToy.new()
	tank.encased = true
	tank.position = e_base + Vector3(0.0, 1.1, 0.0)
	tank.setup(_city, Vector3.FORWARD, false)
	root.add_child(tank)
	await _step(30)
	_check(tank.encased and tank.freeze and int(blasts[0]) == 0 and not tank.depleted,
		"ENCASED_TOY_CRUST PressureTankToy must stay frozen & intact while encased (encased=%s freeze=%s blasts=%d)" % [
			str(tank.encased), str(tank.freeze), int(blasts[0])])

	# Dig the crust free and confirm it unfreezes cleanly without self-detonation.
	_city.world.dig_box(Transform3D(Basis(), e_base + Vector3(0.0, 1.15, 0.0)), Vector3(1.6, 1.8, 1.6), 255, true)
	await _wait_area(AABB(e_base - Vector3(3.0, 2.0, 3.0), Vector3(6.0, 6.0, 6.0)))
	await _step(30)
	_check(not tank.encased and not tank.freeze and int(blasts[0]) == 0,
		"ENCASED_TOY_CRUST PressureTankToy must unfreeze cleanly when dug free (encased=%s freeze=%s blasts=%d)" % [
			str(tank.encased), str(tank.freeze), int(blasts[0])])
	_city.world.exploded.disconnect(on_e)
	if is_instance_valid(tank):
		tank.free()


func _reset_chem(c: ChemBody) -> void:
	if c == null:
		return
	c.burning = 0.0
	c.wet = 0.0
	c.charged = 0.0
	c.frozen = 0.0
	c.oiled = 0.0


func _count_geysers() -> int:
	var count := 0
	for child in _city.get_children():
		if child is Geyser:
			count += 1
	return count


func _wait_area(box: AABB) -> void:
	for _i in 60:
		if _city.world.is_area_ready(box, true):
			break
		await process_frame
	await physics_frame
