# tests/run.sh dig_spray
# DigTool carving + debris burst, foundation immunity, Sprayer projectile building, and self-entombment guard.
extends TestLib

var c: CityWorld


func _run() -> void:
	c = await city()

	print("dig tool")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 3.0, -1.0)), Vector3(1.5, 1.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	var p := player(c, Vector3(0, 2.1, 2.5))
	await wait(0.3)
	p.look_at_point(Vector3(0, 3.0, 0.5))
	await step(2)

	var pre_hit := c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, DigTool.REACH)
	check(not pre_hit.is_empty(), "timber block is within dig reach")
	var dig_center: Vector3 = pre_hit.position - pre_hit.normal * (DigTool.BRUSH * 0.3)
	var density_before := c.world.get_density(dig_center)
	var pieces_before := c.debris.piece_count()

	check(p.dig_tool != null, "player has dig_tool")
	var dug := p.dig_tool.dig_once()
	await step(2)
	check(dug, "dig_once returns true on timber")
	check(c.debris.piece_count() > pieces_before, "digging timber spawns debris pieces (%d)" % (c.debris.piece_count() - pieces_before))
	check(c.world.get_density(dig_center) < density_before, "voxel density at hit center decreased (%.2f -> %.2f)" % [density_before, c.world.get_density(dig_center)])

	print("foundation immunity")
	p.global_position = Vector3(0, 2.1, 5.0)
	await wait(0.2)
	p.look_at_point(Vector3(0, 2.0, 3.5))
	await step(2)
	var found_hit := c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, DigTool.REACH)
	check(int(found_hit.get("material", -1)) == Mat.FOUNDATION, "aiming at foundation")
	var found_density := c.world.get_density(Vector3(0, 1.5, 3.5))
	pieces_before = c.debris.piece_count()
	var dug_found := p.dig_tool.dig_once()
	await step(2)
	check(not dug_found, "dig_once returns false on foundation")
	check(c.debris.piece_count() == pieces_before, "digging foundation spawns 0 pieces")
	check(c.world.get_density(Vector3(0, 1.5, 3.5)) >= found_density - 0.001, "foundation voxel density intact")

	print("sprayer")
	c.world.build_box(Transform3D(Basis(), Vector3(6.0, 3.5, 4.0)), Vector3(1.0, 2.0, 2.0), Mat.ROCK, true)
	await settle(c.world)
	p.global_position = Vector3(1.0, 2.1, 4.0)
	await wait(0.3)
	p.look_at_point(Vector3(5.0, 3.2, 4.0))
	await step(2)

	p.inventory.add_piece(Mat.CONCRETE, 5)
	check(p.sprayer != null, "player has sprayer")
	var fired := p.sprayer.fire_once()
	check(fired, "sprayer fires concrete piece")
	await wait(0.6)
	await settle(c.world)
	check(p.inventory.pouch_total() == 4, "pouch decremented to 4 (%d)" % p.inventory.pouch_total())
	var spray_hit := c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 8.0)
	check(int(spray_hit.get("material", -1)) == Mat.CONCRETE, "sprayed concrete fused onto wall (mat=%s)" % spray_hit.get("material", -1))

	print("self-entombment guard")
	p.global_position = Vector3(0.0, 2.1, 4.0)
	await wait(0.2)
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	var before := p.inventory.pouch_total()
	p.sprayer.fire_once()
	await wait(0.3)
	check(p.inventory.pouch_total() == before, "self-entombment guard refunds piece (%d == %d)" % [p.inventory.pouch_total(), before])

	print("dig fragment and cooldowns")
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 3.0, 4.0)), Vector3(0.8, 0.8, 0.8), Mat.TIMBER, true)
	await settle(c.world)
	var part: RigidBody3D = c.bridge.tear_box(Transform3D(Basis(), Vector3(-5.0, 3.0, 4.0)), Vector3(0.8, 0.8, 0.8), 250)
	var frag: VoxelFragment = c.bridge.fragment_of(part) as VoxelFragment if part else null
	check(part != null and frag != null, "created loose VoxelFragment")
	if part and frag:
		part.freeze = true
		part.global_position = Vector3(-5.0, 3.5, 4.0)
		p.global_position = Vector3(-2.0, 2.1, 4.0)
		await wait(0.2)
		p.look_at_point(part.global_position)
		await step(2)
		var vol_before: float = frag.get_volume()
		pieces_before = c.debris.piece_count()
		check(p.dig_tool.dig_once(), "dig_once digs loose VoxelFragment")
		await step(2)
		check(not is_instance_valid(part) or frag.get_volume() < vol_before, "loose VoxelFragment volume decreased")
		check(c.debris.piece_count() > pieces_before, "digging VoxelFragment spawns debris")

	check(not p.dig_tool.step(0.01, false), "dig_tool.step(false) does not dig")
	check(not p.sprayer.step(0.01, false), "sprayer.step(false) does not spray")
	p.global_position = Vector3(1.0, 2.1, 4.0)
	p.look_at_point(Vector3(5.0, 3.2, 4.0))
	await step(2)
	check(p.sprayer.step(0.0, true), "sprayer.step fires immediately when ready")
	check(not p.sprayer.step(0.02, true), "sprayer.step respects COOLDOWN")
	check(p.sprayer.step(Sprayer.COOLDOWN, true), "sprayer.step fires again after COOLDOWN")

	print("sprayer rigid body and water")
	var block := box(Vector3(3.5, 3.2, 4.0), 50.0, Vector3(0.5, 2.0, 2.0))
	block.freeze = true
	await step(2)
	var pouch_mid := p.inventory.pouch_total()
	p.sprayer.fire_once()
	await wait(0.25)
	check(p.inventory.pouch_total() == pouch_mid - 1, "sprayer against RigidBody3D consumes piece and does not refund")
	block.queue_free()

	c.flood.level = 1.5
	p.global_position = Vector3(0, 2.1, 5.0)
	p.look_at_point(Vector3(0, 0.5, 11.0))
	await step(2)
	pouch_mid = p.inventory.pouch_total()
	p.sprayer.fire_once()
	await wait(0.4)
	check(p.inventory.pouch_total() == pouch_mid - 1, "sprayer into flood water frees without refund")
	c.flood.level = 0.0

	print("spraying climbers")
	check(Sprayer.damage(0) == 0.0 and Sprayer.damage(1) == 0.0 and Sprayer.damage(2) == 5.0 and Sprayer.damage(3) == 15.0
		and Sprayer.damage(4) == 30.0 and Sprayer.damage(5) == 60.0, "damage by hardness")
	var gunner := player(c, Vector3(-3, 2.1, -4))
	gunner.active = false
	gunner.inventory.add_piece(Mat.RUBBLE, 1)
	gunner.inventory.add_piece(Mat.STEEL, 1)
	c.world.build_box(Transform3D(Basis(), Vector3(4.8, 3.5, -4)), Vector3(0.3, 1.5, 2.0), Mat.CONCRETE, true) # it slides: a wall to stop it
	await settle(c.world)
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = Vector3(3, 2.7, -4)
	await wait(1.0)
	gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
	await step(2)
	check(gunner.sprayer.fire_once(), "rubble away")
	var fastest := [0.0]
	await until(0.5, func() -> bool:
		fastest[0] = maxf(fastest[0], Vector2(k.linear_velocity.x, k.linear_velocity.z).length())
		return false)
	check(k.health == Climber.HEALTH and fastest[0] > 2.0, "rubble pushes it and does not hurt (health %.0f, %.1f m/s)" % [k.health, fastest[0]])
	await wait(1.0)
	gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
	await step(2)
	check(gunner.sprayer.fire_once(), "steel away")
	check(await until(1.0, func() -> bool: return k.mode == Climber.DEAD), "one steel piece kills it (health %.0f)" % k.health)
	check(gunner.inventory.pouch_total() == 0, "both pieces used up")

	print("a dead one")
	gunner.inventory.add_piece(Mat.STEEL, 3)
	for i in 3:
		gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
		gunner.sprayer.fire_once()
		await wait(0.1)
	await wait(0.5)
	check(gunner.inventory.pouch_total() == 0, "spraying a dead climber is harmless")
	gunner.queue_free()
