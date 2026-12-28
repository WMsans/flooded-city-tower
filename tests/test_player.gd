# tests/run.sh player
# The body: mantling, climbing what is not slick, surface swimming, falling, riding, rubber.
extends TestLib

var c: CityWorld


## A box of `material` standing on the foundation, its near face at z = `z`.
func wall(material: int, x: float, height: float, z := -2.0) -> void:
	c.world.build_box(Transform3D(Basis(), Vector3(x, 2.0 + height / 2.0, z - 1.0)), Vector3(1.5, height / 2.0, 1.0), material, true)


func fresh(at: Vector3) -> Player:
	var p := player(c, at)
	await step(10)
	return p


func _run() -> void:
	c = await city()
	print("surfaces")
	wall(Mat.CONCRETE, -6.0, 1.5)
	wall(Mat.CONCRETE, -2.0, 2.0)
	wall(Mat.CONCRETE, 2.0, 6.0)
	wall(Mat.GLASS, 6.0, 6.0)
	c.world.build_box(Transform3D(Basis(), Vector3(-6.0, 1.0, -0.25)), Vector3(1.5, 1.0, 2.25), Mat.FOUNDATION, true)
	await settle(c.world)
	var hit: Dictionary = c.world.raycast(Vector3(2, 4, 0), Vector3.FORWARD, 4.0)
	check(not Surface.is_slick(Surface.read(c, null, -1, hit.position)), "concrete is not slick")
	var dry := {"material": Mat.TIMBER, "wetness": 0.1, "frost": 0.0}
	check(not Surface.is_slick(dry) and Surface.is_slick(dry.merged({"wetness": 0.6}, true))
		and Surface.is_slick(dry.merged({"frost": 0.6}, true)) and Surface.is_slick(dry.merged({"material": Mat.ICE}, true)),
		"wet, frosted and ice are, dry timber is not")

	print("mantling")
	var p := await fresh(Vector3(-6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	check(await until(3.0, func() -> bool: return p.global_position.y > 3.4), "a 1.5 m ledge is mantled")
	p.queue_free()
	p = await fresh(Vector3(-2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await wait(1.5)
	check(p.global_position.y < 2.5, "walking into a 2 m wall does not climb it")
	p.queue_free()

	print("climbing")
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true, "siphon": true}
	check(await until(2.0, func() -> bool: return p.state == Player.CLIMB), "concrete is climbed")
	await step(5)
	var y0 := p.global_position.y
	await step(60)
	var rate := (p.global_position.y - y0) * Engine.physics_ticks_per_second / 60.0
	check(absf(rate - Player.CLIMB_SPEED) < 0.15, "at CLIMB_SPEED (%.2f m/s)" % rate)
	check(p.floor_collider() != null and not p.sprayer.siphoning, "hanging from the wall, hands busy")
	var x0 := p.global_position.x
	p.intent = {"move": Vector2(1, 0), "jump": true}
	await step(20)
	check(p.global_position.x - x0 > 0.2, "right on a wall moves right (%.2f)" % (p.global_position.x - x0))
	var z0 := p.global_position.z
	p.intent = {"move": Vector2(0, -1), "jump": true}
	p.release_climb()
	p.velocity = Vector3(0, 0, 8)
	await step(5)
	check(p.state == Player.WALK and p.global_position.z - z0 > 0.3, "knocked off, it does not grab straight back on")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	check(await until(8.0, func() -> bool: return p.global_position.y > 7.9 and p.state == Player.WALK), "over the top")
	check(is_equal_approx(p.health, 100.0), "unhurt")
	p.queue_free()
	p = await fresh(Vector3(6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	check(not await until(2.0, func() -> bool: return p.state == Player.CLIMB or p.global_position.y > 4.0), "glass cannot be climbed")
	p.queue_free()

	print("a moving wall")
	var slab := box(Vector3(0, 5, 6), 1000.0, Vector3(4, 6, 1))
	slab.gravity_scale = 0.0
	p = await fresh(Vector3(0, 2.1, 7.2))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(1.0)
	x0 = p.global_position.x
	for i in 60:
		slab.linear_velocity = Vector3(2, 0, 0)
		await physics_frame
	check(p.global_position.x - x0 > 1.5, "a climber rides a wall moving at 2 m/s (%.1f m)" % (p.global_position.x - x0))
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

	print("boarding a floating raft")
	for material: int in [Mat.FOAM, Mat.TIMBER]:
		var float_raft := c.bodies.spawn(Vector3(14.0, 0.3, 0.0), 0.5, material)
		await wait(3.0)
		p = await fresh(Vector3(11.5, 0.5, 0.0))
		p.rotation.y = -PI * 0.5
		await wait(1.5)
		check(p.state == Player.SWIM, "a swimmer starts in the water beside the %s raft" % ["foam" if material == Mat.FOAM else "timber"])
		p.intent = {"move": Vector2(0, -1), "jump": true}
		check(await until(6.0, func() -> bool: return p.floor_collider() == float_raft and p.is_on_floor()),
			"a swimmer climbs up onto a floating %s raft (at %s)" % ["foam" if material == Mat.FOAM else "timber", p.global_position])
		p.queue_free()
		float_raft.queue_free()
		await step(3)

	print("falls")
	check(Fall.hurt(5.0, 1.6, false) == 0.0 and Fall.hurt(10.0, 1.6, false) == 40.0 and Fall.hurt(25.0, 1.0, false) == 100.0 and Fall.hurt(15.0, 0.15, false) == 7.5, "fall formula (balancing §3.2)")
	check(Fall.hurt(60.0, 1.6, true) == 0.0, "deep water breaks any fall")
	for fall: Array in [[1.2, false], [6.75, true]]: # onto the foundation, as hard as steel
		p = await fresh(Vector3(-1.5, 2.0 + fall[0] + 0.05, 1.5))
		await wait(1.5)
		check((p.health < 100.0) == fall[1], "falling %.1f m %s" % [fall[0], "hurts" if fall[1] else "is free"])
		p.queue_free()
	var f_hit: Dictionary = c.world.raycast(Vector3(-1.5, 4.0, 1.5), Vector3.DOWN, 4.0)
	var f_y: float = f_hit.position.y if not f_hit.is_empty() else 2.0
	p = player(c, Vector3(-1.5, f_y + 12.0, 1.5))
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
