# tests/run.sh player
# The body: mantling, climbing what is not slick, surface swimming, falling, riding.
extends TestLib

var c: CityWorld


## A box of `material` standing on the foundation, its near face at z = `z`.
func wall(material: int, x: float, height: float, z := -2.0) -> void:
	c.world.build_box(Transform3D(Basis(), Vector3(x, 2.0 + height / 2.0, z - 1.0)), Vector3(1.5, height / 2.0, 1.0), material, true)


func fresh(at: Vector3) -> Player:
	var p := player(c, at)
	await step(10)
	return p


## The highest the player gets over `s` seconds, failing at once if it ever climbs.
func highest(p: Player, s: float) -> float:
	var top := p.global_position.y
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		top = maxf(top, p.global_position.y)
		if p.state == Player.CLIMB:
			return INF
		await physics_frame
	return top


func _run() -> void:
	c = await city()
	print("surfaces")
	wall(Mat.CONCRETE, -6.0, 1.5)
	wall(Mat.BRICK, -2.0, 2.0)
	wall(Mat.BRICK, 2.0, 6.0)
	wall(Mat.GLASS, 6.0, 6.0)
	wall(Mat.TIMBER, 6.0, 6.0, 6.0)
	await settle(c.world)
	var hit: Dictionary = c.world.raycast(Vector3(-6, 2.5, 0), Vector3.BACK * -1.0, 4.0)
	var s := Surface.read(c, null, -1, hit.position)
	check(s.material == Mat.CONCRETE and Surface.is_slick(s), "concrete is slick")
	hit = c.world.raycast(Vector3(2, 4, 0), Vector3.BACK * -1.0, 4.0)
	s = Surface.read(c, null, -1, hit.position)
	check(s.material == Mat.BRICK and not Surface.is_slick(s), "brick is not slick")
	hit = c.world.raycast(Vector3(6, 4, 0), Vector3.FORWARD, 4.0)
	check(Surface.is_slick(Surface.read(c, null, -1, hit.position)), "glass is")
	check(Surface.is_slick({"material": Mat.ICE, "wetness": 0.0, "frost": 0.0}), "ice is")
	check(Surface.is_slick({"material": Mat.TIMBER, "wetness": 0.6, "frost": 0.0}), "wet timber is")
	check(not Surface.is_slick({"material": Mat.TIMBER, "wetness": 0.1, "frost": 0.0}), "dry timber is not")

	print("mantling")
	var p := await fresh(Vector3(-6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	check(await until(3.0, func() -> bool: return p.global_position.y > 3.4), "a 1.5 m ledge is mantled")
	p.queue_free()
	p = await fresh(Vector3(-2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(1.5, func() -> bool: return p.state == Player.CLIMB), "walking into a 2 m wall auto-latches")
	check(await until(2.5, func() -> bool: return p.global_position.y > 3.9 and p.state == Player.WALK), "and climbs over the 2 m wall")
	p.queue_free()

	print("climbing")
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(1.5, func() -> bool: return p.state == Player.CLIMB), "auto-latches on walking into brick")
	check(p.floor_collider() != null, "and hanging from the wall")
	var y0 := p.global_position.y
	await wait(1.0)
	check(p.global_position.y - y0 >= 4.0, "brick: >= 4 m in 1 s (%.1f)" % (p.global_position.y - y0))
	check(await until(3.0, func() -> bool: return p.global_position.y > 7.9 and p.state == Player.WALK), "over the top")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await until(1.5, func() -> bool: return p.state == Player.CLIMB)
	await wait(0.5)
	check(p.state == Player.CLIMB and p.global_position.y > 3.0, "climbed up before descending")
	p.intent = {"move": Vector2(0, 1), "jump": false}
	check(await until(2.0, func() -> bool: return p.state == Player.WALK and p.is_on_floor() and p.global_position.y < 2.3), "climbing down onto floor returns to WALK")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await until(1.5, func() -> bool: return p.state == Player.CLIMB)
	await wait(0.4)
	check(p.state == Player.CLIMB and p.global_position.y > 3.0, "climbed up before wall-jump")
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await step(1)
	check(p.state == Player.WALK and p.velocity.y > 5.0 and p.velocity.z > 3.0, "wall-jump launches away from wall (vy=%.1f, vz=%.1f)" % [p.velocity.y, p.velocity.z])
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await wait(0.1)
	check(p.state != Player.CLIMB, "wall-jump respects 0.2 s relatch cooldown")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await until(1.5, func() -> bool: return p.state == Player.CLIMB)
	await wait(0.4)
	check(p.state == Player.CLIMB and p.global_position.y > 3.0, "climbed up before dive drop-off")
	p.intent = {"move": Vector2(0, -1), "jump": false, "dive": true}
	await step(1)
	check(p.state == Player.WALK, "dive drops off wall")
	p.intent = {"move": Vector2(0, -1), "jump": false, "dive": false}
	await wait(0.1)
	check(p.state != Player.CLIMB, "dive drop-off respects 0.2 s relatch cooldown")
	check(await until(0.4, func() -> bool: return p.state == Player.CLIMB), "re-latches after 0.2 s cooldown expires")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(0.5)
	var x1 := p.global_position.x
	p.intent = {"move": Vector2(1, -1), "jump": true}
	await wait(0.4)
	check(p.global_position.x - x1 > 0.3, "right on a wall moves right (%.2f)" % (p.global_position.x - x1))
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(0.5)
	p.rotate_y(PI) # back turned to the wall: right must still be right
	x1 = p.global_position.x
	p.intent = {"move": Vector2(1, -1), "jump": true}
	await wait(0.4)
	check(x1 - p.global_position.x > 0.3, "with the back to the wall, right is still right (%.2f)" % (x1 - p.global_position.x))
	p.queue_free()
	p = await fresh(Vector3(6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	var top := await highest(p, 3.0)
	check(top < 4.0, "glass cannot be climbed: no higher than a hop (%.1f)" % top)
	p.queue_free()
	var wet := Vector3(6, 4, 5.0)
	c.world.add_element_box(Transform3D(Basis(), wet), Vector3(2, 3, 1.2), {"wetness": 1.0}, 5.0)
	await wait(0.5)
	p = await fresh(Vector3(6, 2.1, 6.6))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	top = await highest(p, 3.0)
	check(top < 4.0, "nor wet timber (%.1f)" % top)
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await until(1.5, func() -> bool: return p.state == Player.CLIMB)
	await wait(0.4)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await step(2)
	check(p.state == Player.CLIMB, "hanging on wall before digging")
	c.world.dig_sphere(p._wall_point - p._wall_normal * 0.5, 2.0, 255)
	check(await until(0.3, func() -> bool: return p.state == Player.WALK), "digging away wall drops climber to WALK within 0.3 s")
	p.queue_free()

	print("a moving wall")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 14, 6)), Vector3(2.0, 3.0, 0.5), Mat.BRICK, true)
	await settle(c.world)
	var slab := c.bodies.tear_box(Transform3D(Basis(), Vector3(0, 14, 6)), Vector3(2.2, 3.2, 0.7), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0, 14, 6)), Vector3(2.5, 3.5, 1.0), 250, true)
	await settle(c.world)
	slab.remove_meta(&"kept_frozen")
	slab.freeze = false
	slab.gravity_scale = 0.0
	slab.lock_rotation = true
	slab.mass = 1000.0
	slab.global_position = Vector3(0, 5, 6)
	await step(2)
	p = await fresh(Vector3(0, 2.1, 7.2))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await until(1.0, func() -> bool: return p.state == Player.CLIMB)
	await wait(0.3)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	var x0 := p.global_position.x
	for i in 60:
		slab.linear_velocity = Vector3(2, 0, 0)
		await physics_frame
	check(p.state == Player.CLIMB and p.global_position.x - x0 > 1.5, "a climber rides a wall moving at 2 m/s (%.1f m)" % (p.global_position.x - x0))
	slab.queue_free()
	p.queue_free()

	print("riding")
	var raft := box(Vector3(0, 2.6, 0), 2000.0, Vector3(4, 0.4, 4))
	await wait(0.5)
	p = await fresh(Vector3(0, 3.1, 0))
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(0.5)
	var px := p.global_position.x
	for i in 60:
		raft.linear_velocity = Vector3(2, raft.linear_velocity.y, 0)
		await physics_frame
	check(p.global_position.x - px > 1.5, "a player standing on a moving part is carried (%.1f m)" % (p.global_position.x - px))
	check(p.floor_collider() == raft, "and stands on it")
	raft.queue_free()
	p.queue_free()

	print("water")
	check(is_equal_approx(Player.MAX_HEALTH, 100.0), "MAX_HEALTH is 100")
	c.flood.level = 2.0
	p = await fresh(Vector3(14, 2.0, 0))
	await wait(1.0)
	check(p.state == Player.SWIM, "in deep water the body swims")
	check(p.camera.global_position.y > c.flood.level, "head above water")
	p.intent = {"move": Vector2.ZERO, "jump": false, "dive": true}
	await wait(3.0)
	check(p.camera.global_position.y > c.flood.level, "dive intent does not submerge swimmer")
	check(is_equal_approx(p.health, Player.MAX_HEALTH), "surface swimming deals no drowning harm (%.0f)" % p.health)
	p.queue_free()
	c.flood.level = 0.0

	print("falls")
	check(Fall.hurt(5.0, 1.6, false) == 0.0 and Fall.hurt(10.0, 1.6, false) == 40.0 and Fall.hurt(25.0, 1.0, false) == 100.0 and Fall.hurt(15.0, 0.15, false) == 7.5, "fall formula (balancing §3.2)")
	check(Fall.hurt(60.0, 1.6, true) == 0.0, "deep water breaks any fall")
	for fall: Array in [[1.2, false], [6.75, true]]: # onto the foundation, as hard as steel
		p = await fresh(Vector3(-6, 2.0 + fall[0] + 0.05, 6))
		await wait(1.5)
		check((p.health < 100.0) == fall[1], "falling %.1f m %s" % [fall[0], "hurts" if fall[1] else "is free"])
		p.queue_free()
	var f_hit: Dictionary = c.world.raycast(Vector3(-6, 4.0, 6), Vector3.DOWN, 4.0)
	var f_y: float = f_hit.position.y if not f_hit.is_empty() else 2.0
	p = player(c, Vector3(-6, f_y + 12.0, 6))
	await until(2.5, func() -> bool: return p.is_on_floor())
	var lost := 100.0 - p.health
	check(absf(lost - 56.0) <= 1.0, "12 m drop onto foundation loses 56 HP (lost %.1f)" % lost)
	p.queue_free()
	var pad_pos := Vector3(-2.0, 2.0, 5.0)
	c.world.build_box(Transform3D(Basis(), pad_pos), Vector3(1.5, 0.5, 1.5), Mat.RUBBER, true)
	await settle(c.world)
	var pad_hit: Dictionary = c.world.raycast(Vector3(-2.0, 6.0, 5.0), Vector3.DOWN, 6.0)
	var pad_y: float = pad_hit.position.y if not pad_hit.is_empty() else 2.5
	p = player(c, Vector3(-2.0, pad_y + 12.0, 5.0))
	var landed_once := false
	var bounced_vy := 0.0
	for i in 150:
		await physics_frame
		if landed_once:
			bounced_vy = p.velocity.y
			break
		if p.is_on_floor():
			landed_once = true
	check(landed_once and is_equal_approx(p.health, 100.0) and bounced_vy > 0.0,
		"12 m onto rubber: 0 HP lost and bounces up (hp %.0f, vy %.1f)" % [p.health, bounced_vy])
	p.queue_free()
	p = await fresh(Vector3(-2.0, pad_y + 0.1, 5.0))
	var rubber_bounces := [0]
	p.bounced.connect(func(src: StringName) -> void:
		if src == &"rubber":
			rubber_bounces[0] += 1)
	p.intent = {"move": Vector2.ZERO, "jump": true}
	await step(1)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	var peak := p.global_position.y
	for i in 120:
		await physics_frame
		peak = maxf(peak, p.global_position.y)
	var rise := peak - pad_y
	check(rise >= 6.0 and rise <= 8.0 and rubber_bounces[0] == 1,
		"rubber jump peaks 6..8 m and emits bounced(&\"rubber\") once (rise %.2f, emits %d)" % [rise, rubber_bounces[0]])
	p.queue_free()
	var spray_target := Vector3(-4.0, 2.0, 0.0)
	p = await fresh(Vector3(-4.0, 2.1, 2.0))
	stock(p, Mat.FOAM, 10)
	p.look_at_point(spray_target)
	await step(2)
	p.sprayer.spray_once()
	await until(1.5, func() -> bool: return c.built.has(spray_target))
	check(c.built.has(spray_target) and not c.built.has(Vector3(3.0, 2.0, 3.0)),
		"sprayed foam marks city.built; unbuilt foundation stays false")
	p.queue_free()
	p = await fresh(Vector3(14, 8.0, 0))
	c.flood.level = 2.0
	await wait(2.0)
	check(is_equal_approx(p.health, 100.0), "falling 6 m into 2 m of water is free")
	p.queue_free()
	c.flood.level = 90.0 # deep water breaks every fall: a plunge of 115 m is stopped, and surfaces within a breath
	p = await fresh(Vector3(14, 205.0, 0))
	var deepest := [INF]
	await until(33.0, func() -> bool:
		deepest[0] = minf(deepest[0], p.global_position.y)
		return false)
	check(p.state != Player.DEAD and is_equal_approx(p.health, 100.0) and p.camera.global_position.y > c.flood.level,
		"a 115 m plunge into deep water: alive, unhurt and afloat 30 s on (health %.0f, %.1f m under at most)" % [p.health, c.flood.level - deepest[0]])
	p.queue_free()
	c.flood.level = 0.0

	print("climb grip burst, hands busy, shedding, overhangs")
	check(is_equal_approx(Player.GRIP, 7.0) and is_equal_approx(Player.CLIMB_SPEED, 4.5) and is_equal_approx(Player.CLIMB_SPRINT_SPEED, 6.5),
		"climb constants match spec")
	c.world.build_box(Transform3D(Basis(), Vector3(-22.0, 1.5, 0.0)), Vector3(10.0, 0.5, 10.0), Mat.FOUNDATION, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-28.0, 12.0, -3.0)), Vector3(1.5, 10.0, 1.0), Mat.BRICK, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-24.0, 5.0, -3.0)), Vector3(1.5, 3.0, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-20.0, 5.0, -3.0)), Vector3(1.5, 3.0, 1.0), Mat.BRICK, true)
	await settle(c.world)
	c.world.add_element_box(Transform3D(Basis(), Vector3(-20.0, 3.5, -2.2)), Vector3(1.6, 2.0, 0.8), {"wetness": 0.4}, 6.0, 20.0)
	await wait(0.5)

	p = await fresh(Vector3(-28.0, 2.1, -0.8))
	check(p.hands_free(), "hands_free() is true while walking")
	var start_y := p.global_position.y
	var max_y := start_y
	p.intent = {"move": Vector2(0, -1), "jump": false, "sprint": false}
	var climbed := false
	var dropped := false
	for _i in 300:
		await physics_frame
		max_y = maxf(max_y, p.global_position.y)
		if p.state == Player.CLIMB:
			climbed = true
		elif climbed and p.state == Player.WALK:
			dropped = true
			break
	var gain := max_y - start_y
	check(climbed and dropped and gain >= 6.5 and gain <= 7.5,
		"20 m brick wall drops after 6.5..7.5 m gain (%.2f m, grip=%.2f)" % [gain, p.grip])
	p.intent = {"move": Vector2.ZERO, "jump": false}
	check(await until(2.5, func() -> bool: return p.is_on_floor()), "dropped climber lands on floor")
	await wait(0.2)
	check(p.grip < 0.05, "after 0.2 s on floor grip is unchanged (%.2f)" % p.grip)
	await wait(1.8)
	check(is_equal_approx(p.grip, Player.GRIP), "after 2.0 s total on floor grip refills to GRIP (%.2f)" % p.grip)
	p.queue_free()

	p = await fresh(Vector3(-28.0, 2.1, -0.8))
	start_y = p.global_position.y
	max_y = start_y
	p.intent = {"move": Vector2(0, -1), "jump": false, "sprint": true}
	climbed = false
	dropped = false
	for _i in 300:
		await physics_frame
		max_y = maxf(max_y, p.global_position.y)
		if p.state == Player.CLIMB:
			climbed = true
		elif climbed and p.state == Player.WALK:
			dropped = true
			break
	gain = max_y - start_y
	check(climbed and dropped and gain >= 4.2 and gain <= 5.2,
		"20 m brick wall sprint drops after 4.2..5.2 m gain (%.2f m)" % gain)
	p.queue_free()

	p = await fresh(Vector3(-24.0, 2.1, -0.8))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	top = await highest(p, 1.0)
	check(top < 3.0, "concrete wall never latches (top %.2f)" % top)
	p.queue_free()

	p = await fresh(Vector3(-20.0, 2.1, -0.8))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	top = await highest(p, 1.0)
	check(top < 3.0, "wet brick wall (>= 0.3) never latches (top %.2f)" % top)
	p.queue_free()

	p = await fresh(Vector3(-28.0, 2.1, -0.8))
	stock(p, Mat.FOAM, 12)
	p.look_at_point(Vector3(-28.0, 3.5, -2.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(1.5, func() -> bool: return p.state == Player.CLIMB), "latched onto brick before hands-busy check")
	check(not p.hands_free(), "hands_free() is false while climbing")
	var tank_before := p.sprayer.tank.total()
	p.intent = {"move": Vector2.ZERO, "jump": false, "siphon": true, "spray": true}
	await wait(1.0)
	check(p.state == Player.CLIMB and p.sprayer.tank.total() == tank_before,
		"hands busy while climbing: tank unchanged after 1 s (%d -> %d)" % [tank_before, p.sprayer.tank.total()])
	c.world.add_element_sphere(p._wall_point, 1.0, {"wetness": 0.6}, 3.0, 20.0)
	check(await until(1.0, func() -> bool: return p.state == Player.WALK),
		"shedding: wall turning wet while climbing drops player to WALK")
	p.queue_free()

	c.world.build_box(Transform3D(Basis(), Vector3(-16.0, 14.0, -3.0)), Vector3(1.5, 2.5, 0.5), Mat.BRICK, true)
	await settle(c.world)
	var oh_slab := c.bodies.tear_box(Transform3D(Basis(), Vector3(-16.0, 14.0, -3.0)), Vector3(1.7, 2.7, 0.7), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(-16.0, 14.0, -3.0)), Vector3(2.0, 3.0, 1.0), 250, true)
	await settle(c.world)
	if oh_slab:
		oh_slab.remove_meta(&"kept_frozen")
		oh_slab.freeze = true
		oh_slab.global_position = Vector3(-16.0, 4.2, -3.0)
		oh_slab.rotation = Vector3(0.35, 0.0, 0.0)
		await step(2)
		p = await fresh(Vector3(-16.0, 2.1, -1.5))
		p.intent = {"move": Vector2(0, -1), "jump": true}
		top = await highest(p, 1.0)
		check(top < 4.5, "overhang (normal.y < OVERHANG_Y) never latches (top %.2f)" % top)
		p.queue_free()
		oh_slab.rotation = Vector3(0.05, 0.0, 0.0)
		await step(2)
		p = await fresh(Vector3(-16.0, 2.1, -1.5))
		p.intent = {"move": Vector2(0, -1), "jump": false}
		check(await until(1.5, func() -> bool: return p.state == Player.CLIMB),
			"near-vertical wall with normal.y >= OVERHANG_Y latches")
		p.queue_free()
		oh_slab.queue_free()

	print("charged rubber")
	check(is_equal_approx(ChargedRubber.LIFE, 20.0), "ChargedRubber.LIFE is 20.0")
	var flat_pad := Vector3(2.0, 2.0, 0.0)
	c.world.build_box(Transform3D(Basis(), flat_pad), Vector3(1.5, 0.5, 1.5), Mat.RUBBER, true)
	var slope_pad := Vector3(0.0, 3.5, 6.0)
	c.world.build_box(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(45.0)), slope_pad), Vector3(1.5, 0.5, 1.5), Mat.RUBBER, true)
	var shot_pad := Vector3(-4.0, 2.0, 5.0)
	c.world.build_box(Transform3D(Basis(), shot_pad), Vector3(1.0, 0.5, 1.0), Mat.RUBBER, true)
	var scan_pad := Vector3(-5.0, 2.0, 0.0)
	c.world.build_box(Transform3D(Basis(), scan_pad), Vector3(1.0, 0.5, 1.0), Mat.RUBBER, true)
	await settle(c.world)

	var flat_hit: Dictionary = c.world.raycast(Vector3(2.0, 5.0, 0.0), Vector3.DOWN, 5.0)
	var flat_top: Vector3 = flat_hit.position if not flat_hit.is_empty() else Vector3(2.0, 2.5, 0.0)
	c.charged_rubber.charge(flat_top, 1.5)
	check(c.charged_rubber.is_charged(flat_top), "charge() marks flat pad")
	p = await fresh(flat_top + Vector3(0.0, 0.1, 0.0))
	await wait(0.3)
	check(is_equal_approx(p.health, 100.0) and is_zero_approx(p.chem.charged),
		"standing on charged rubber never shocks (hp=%.1f, charged=%.2f)" % [p.health, p.chem.charged])
	var charged_bounces := [0]
	p.bounced.connect(func(src: StringName) -> void:
		if src == &"charged_rubber":
			charged_bounces[0] += 1)
	p.intent = {"move": Vector2.ZERO, "jump": true}
	await step(1)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	var cr_peak := p.global_position.y
	for i in 150:
		await physics_frame
		cr_peak = maxf(cr_peak, p.global_position.y)
	var cr_rise := cr_peak - flat_top.y
	check(cr_rise >= 14.0 and cr_rise <= 18.0 and charged_bounces[0] == 1,
		"charged rubber jump peaks 14..18 m and emits bounced(&\"charged_rubber\") once (rise %.2f, emits %d)" % [cr_rise, charged_bounces[0]])
	p.queue_free()

	var slope_hit: Dictionary = c.world.raycast(Vector3(0.0, 6.0, 6.0), Vector3.DOWN, 6.0)
	var slope_top: Vector3 = slope_hit.position if not slope_hit.is_empty() else Vector3(0.0, 4.1, 6.0)
	c.charged_rubber.charge(slope_top, 1.5)
	p = await fresh(slope_top + Vector3(0.0, 0.15, 0.0))
	check(p.is_on_floor(), "player stands on 45-degree rubber pad")
	var start_xz := Vector2(p.global_position.x, p.global_position.z)
	p.intent = {"move": Vector2.ZERO, "jump": true}
	await step(1)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	var horiz_travel := 0.0
	for i in 240:
		await physics_frame
		horiz_travel = maxf(horiz_travel, Vector2(p.global_position.x, p.global_position.z).distance_to(start_xz))
		if p.is_on_floor() or p.global_position.y <= 0.5:
			break
	check(horiz_travel > 10.0,
		"45-degree charged rubber pad launches > 10 m horizontally before landing (%.2f m)" % horiz_travel)
	p.queue_free()

	c.flood.level = 2.5
	c.flood.harmful = false
	p = await fresh(slope_top + Vector3(0.0, 0.15, 0.0))
	p.intent = {"move": Vector2.ZERO, "jump": true}
	await step(1)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	check(await until(4.0, func() -> bool: return p.state == Player.SWIM),
		"launched off charged pad lands in deep day water")
	await wait(0.5)
	check(is_equal_approx(p.health, 100.0) and p.state != Player.DEAD,
		"launched off charged pad into deep day water takes 0 damage (hp=%.1f)" % p.health)
	p.queue_free()
	c.flood.level = 0.0

	var shot_hit: Dictionary = c.world.raycast(Vector3(-4.0, 5.0, 5.0), Vector3.DOWN, 5.0)
	var shot_top: Vector3 = shot_hit.position if not shot_hit.is_empty() else Vector3(-4.0, 2.5, 5.0)
	p = await fresh(Vector3(-4.0, 2.6, 2.5))
	stock(p, Mat.WATER, 4, {&"charge": 1.0})
	p.look_at_point(shot_top)
	await step(2)
	p.sprayer.spray_once()
	check(await until(1.5, func() -> bool: return c.charged_rubber.is_charged(shot_top)),
		"charged shot (charge >= 0.5) hitting rubber charges it")
	p.queue_free()
	p = await fresh(shot_top + Vector3(0.0, 0.1, 0.0))
	await wait(0.4)
	check(is_equal_approx(p.health, 100.0) and is_zero_approx(p.chem.charged),
		"standing on shot-charged rubber never shocks (hp=%.1f, charged=%.2f)" % [p.health, p.chem.charged])
	p.queue_free()

	var scan_hit: Dictionary = c.world.raycast(Vector3(-5.0, 5.0, 0.0), Vector3.DOWN, 5.0)
	var scan_top: Vector3 = scan_hit.position if not scan_hit.is_empty() else Vector3(-5.0, 2.5, 0.0)
	p = await fresh(scan_top + Vector3(0.0, 0.1, 0.0))
	c.world.add_element_sphere(scan_top, 1.0, {"charge": 1.0}, 1.0, 20.0)
	check(await until(1.5, func() -> bool: return c.charged_rubber.is_charged(scan_top)),
		"0.5 s scanner detects rubber near player with charge >= 0.3")
	check(is_equal_approx(p.health, 100.0) and is_zero_approx(p.chem.charged),
		"standing on voxel-charged rubber never shocks (hp=%.1f, charged=%.2f)" % [p.health, p.chem.charged])
	p.queue_free()

	var exp_spot := Vector3(50.0, 10.0, 50.0)
	c.charged_rubber.charge(exp_spot, 1.5)
	check(c.charged_rubber.is_charged(exp_spot), "charged spot is active before expiry")
	await wait(21.0)
	check(not c.charged_rubber.is_charged(exp_spot), "after 21 s is_charged is false")
