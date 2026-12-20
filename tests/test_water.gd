# tests/run.sh water
# The flood: what floats and what sinks, and bodies wholly deep under the flood culled unless a player stands on them.
extends TestLib

var c: CityWorld
const SEA := Vector3(16, 0, 0) ## open water by the foundation


## A part of `material`, torn from a block built on the foundation and set down at `at`.
func piece(material: int, half: Vector3, at: Vector3) -> RigidBody3D:
	var spot := Vector3(-4, 2.0 + half.y + 0.5, -4)
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), material, true)
	await settle(c.world)
	var p := c.bodies.tear_box(Transform3D(Basis(), spot), half, 250)
	c.world.dig_box(Transform3D(Basis(), spot), half + Vector3(0.6, 0.6, 0.6), 250, true)
	p.global_position = at
	return p


func _run() -> void:
	c = await city()
	print("floating")
	var raft := await piece(Mat.TIMBER, Vector3(1, 0.25, 1), SEA + Vector3(0, 1, 0))
	var concrete := await piece(Mat.CONCRETE, Vector3(0.5, 0.5, 0.5), SEA + Vector3(4, 1, 0))
	var steel := await piece(Mat.STEEL, Vector3(0.5, 0.5, 0.5), SEA + Vector3(-4, 1, 0))
	await wait(4.0)
	var top := raft.global_position.y + 0.25
	check(top > 0.05 and raft.global_position.y > -0.5, "a timber slab floats, its top out of the water (%.2f)" % top)
	var lowest := INF
	var highest := -INF
	for i in 120:
		lowest = minf(lowest, raft.global_position.y)
		highest = maxf(highest, raft.global_position.y)
		await physics_frame
	check(highest - lowest < 0.1, "and settles: it bobs less than 10 cm (%.2f)" % (highest - lowest))
	check(concrete.global_position.y < -3.0 and steel.global_position.y < -3.0, "concrete and steel sink (%.1f, %.1f)" % [concrete.global_position.y, steel.global_position.y])
	var p := player(c, raft.global_position + Vector3(0, 0.6, 0))
	await wait(1.5)
	check(p.floor_collider() == raft and p.state == Player.WALK, "and carries a player")
	p.queue_free()
	raft.queue_free()
	concrete.queue_free()
	steel.queue_free()

	print("culling")
	var deep := box(Vector3(20, 3.0, 0), 50.0, Vector3(2, 2, 2))
	deep.freeze = true
	deep.reparent(c.parts)
	var shallow := box(Vector3(20, 5.5, 4), 50.0, Vector3(2, 2, 2))
	shallow.freeze = true
	shallow.reparent(c.parts)
	var stood := box(Vector3(-5, 3.0, 5), 400.0, Vector3(2, 2, 2))
	stood.freeze = true
	stood.reparent(c.parts)
	var stander := player(c, stood.global_position + Vector3(0, 1.1, 0))
	stander.active = true
	await wait(0.5)
	var cull: TowerCull = c.get_node("TowerCull")
	c.flood.level = 13.0
	var removed := cull.sweep()
	await step(3)
	check(removed >= 1 and not is_instance_valid(deep), "a body wholly CULL_DEPTH under the flood is gone (%d)" % removed)
	check(is_instance_valid(shallow), "a body reaching within CULL_DEPTH of the flood stays")
	check(is_instance_valid(stood), "a deep body a player stands on stays")
	stander.queue_free()
	shallow.queue_free()
	stood.queue_free()
	c.flood.level = 0.0

	print("surface swimming")
	c.flood.level = 6.0
	var swimmer := player(c, SEA + Vector3(0, 6.0, 0))
	swimmer.active = true
	await wait(1.0)
	check(swimmer.state == Player.SWIM, "in deep water the player swims")
	swimmer.intent = {"move": Vector2.ZERO, "jump": false, "dive": true}
	var dipped := false
	for i in 180:
		await physics_frame
		if swimmer.camera.global_position.y <= c.flood.level:
			dipped = true
	check(not dipped and swimmer.camera.global_position.y > c.flood.level,
		"holding dive in deep water for 3 s keeps the head above flood.level (head %.2f vs flood %.2f)" % [swimmer.camera.global_position.y, c.flood.level])
	swimmer.queue_free()
	c.flood.level = 0.0

	print("harmful night water")
	check(is_equal_approx(Player.NIGHT_WATER, 14.0), "Player.NIGHT_WATER is 14.0 HP/s")
	check(not c.flood.harmful, "flood starts non-harmful")
	var day_water_color: Color = c.flood.material.get_shader_parameter(&"water_color")
	c.flood.level = 6.0
	c.flood.harmful = false
	swimmer = player(c, SEA + Vector3(0, 6.0, 0))
	swimmer.active = true
	await step(300) # 5 s in non-harmful water
	check(swimmer.state == Player.SWIM and is_equal_approx(swimmer.health, 100.0),
		"harmful = false, swim 5 s -> health 100 (%.1f)" % swimmer.health)
	c.flood.harmful = true
	var night_water_color: Color = c.flood.material.get_shader_parameter(&"water_color")
	check(night_water_color.is_equal_approx(Color(0.08, 0.07, 0.2)),
		"harmful flood shifts material water_color to dark indigo (%s)" % night_water_color)
	await step(60) # 1 s in harmful night water
	check(absf(swimmer.health - 86.0) <= 1.5,
		"harmful = true, swim 1 s -> health 86 +- 1.5 (%.2f)" % swimmer.health)
	var died_count := [0]
	var lost_count := [0]
	var rs := RunState.new()
	var rc_dead := RunClock.new()
	rs.clock = rc_dead
	_root.add_child(rc_dead)
	_root.add_child(rs)
	rs.watch_player(swimmer)
	rs.lost.connect(func(_why: StringName) -> void: lost_count[0] += 1)
	swimmer.died.connect(func(_p: Player) -> void: died_count[0] += 1)
	swimmer.health = 0.35 # burning (5/s) + charged (8/s) leave ~0.13 HP; night water (14/s) finishes in same frame
	swimmer.chem.burning = 1.0
	swimmer.chem.charged = 1.0
	await step(1)
	swimmer.hurt(200.0)
	await step(3)
	check(died_count[0] == 1 and lost_count[0] == 1 and swimmer.state == Player.DEAD,
		"harmful + burning + charged + hurt(200) emits died once and loses run once (died=%d lost=%d)" % [died_count[0], lost_count[0]])
	rs.queue_free()
	rc_dead.queue_free()
	swimmer.queue_free()

	# Falling from height into deep night water takes no fall damage, DPS starts at once
	var diver := player(c, SEA + Vector3(0, 21.0, 0))
	diver.active = true
	await until(3.0, func() -> bool: return diver.state == Player.SWIM)
	var hp_at_entry := diver.health
	check(hp_at_entry > 95.0, "fall into deep night water takes no fall damage (hp=%.2f)" % hp_at_entry)
	await step(60)
	check(absf((hp_at_entry - diver.health) - 14.0) <= 1.5,
		"night water DPS starts at once on entry (lost %.2f)" % (hp_at_entry - diver.health))
	diver.queue_free()

	# RunClock keeps Flood.harmful synced across phases and silent scrubs
	var rc := RunClock.new()
	rc.flood = c.flood
	rc.durations = {RunClock.DAY: 10.0, RunClock.DUSK: 4.0, RunClock.NIGHT: 8.0}
	_root.add_child(rc)
	rc.set_phase_progress(RunClock.DAY, 0.5, true)
	check(not c.flood.harmful, "RunClock DAY -> harmful false")
	rc.set_phase_progress(RunClock.DUSK, 0.5, true)
	check(not c.flood.harmful, "RunClock DUSK -> harmful false")
	rc.set_phase_progress(RunClock.NIGHT, 0.0, true)
	check(c.flood.harmful, "RunClock NIGHT (silent scrub) -> harmful true")
	rc.set_phase_progress(RunClock.DAWN, 1.0, true)
	check(not c.flood.harmful, "RunClock DAWN (silent scrub) -> harmful false")
	rc.queue_free()
	c.flood.harmful = false
	check((c.flood.material.get_shader_parameter(&"water_color") as Color).is_equal_approx(day_water_color),
		"non-harmful restores base water_color")
	c.flood.level = 0.0

	print("cost")
	var many: Array[RigidBody3D] = []
	for i in 300:
		var b := box(SEA + Vector3(4 + (i % 15) * 1.6, 0.2, -12 + (i / 15) * 1.6), 300.0, Vector3(1, 0.6, 1))
		b.reparent(c.parts)
		b.linear_velocity = Vector3(0.5, 0, 0) # under way, so none is asleep
		many.append(b)
	await wait(0.5)
	var buoy: Buoyancy = c.get_node("Buoyancy")
	var worst := 0.0
	var total := 0.0
	for i in 120:
		await physics_frame
		worst = maxf(worst, buoy.last_usec)
		total += buoy.last_usec
	check(total / 120.0 <= 1500.0, "300 floating parts: %.2f ms a frame (worst %.2f)" % [total / 120000.0, worst / 1000.0])
