# tests/run.sh climbers
# Climbers: up any wall that is not slick, round overhangs, chewing through what stops them (never the drowned foot
# of a tower), moved by everything that moves things, never held by the hand, and never left inside a wall.
extends TestLib

var c: CityWorld
var bait: Player ## a player that stands still where it is put: what the climbers seek


func climber(at: Vector3, idle := false) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = idle
	_root.add_child(k)
	k.global_position = at
	return k


func pillar(at: Vector3, half: Vector3, material := Mat.CONCRETE) -> void:
	c.world.build_box(Transform3D(Basis(), at), half, material, true)


func near(k: Climber, to: Vector3, d: float) -> bool:
	return is_instance_valid(k) and k.global_position.distance_to(to) < d


func _run() -> void:
	c = await city()
	bait = player(c, Vector3(30, 6, 30))
	bait.active = false

	print("up a tower")
	pillar(Vector3(-4, 8, 0), Vector3(1.5, 6, 1.5)) # 12 m from the foundation's top, 14 m from the water
	await settle(c.world)
	bait.global_position = Vector3(-4, 14.0, 0)
	var k := climber(Vector3(18, -0.5, 0))
	check(await until(25.0, func() -> bool: return near(k, bait.global_position, 2.0)),
		"from the water to a player on a 12 m tower in 25 s (%s, %s)" % [k.global_position.snappedf(0.1), k.mode])
	check(k.mode == Climber.CRAWL, "crawling")
	k.queue_free()

	print("an overhang")
	pillar(Vector3(4, 6, 0), Vector3(1, 4, 1))
	pillar(Vector3(4, 10.5, 0), Vector3(2.5, 0.5, 2.5)) # a cap 1.5 m wider all round
	await settle(c.world)
	bait.global_position = Vector3(4, 11.0, 0)
	k = climber(Vector3(7, 2.6, 4))
	check(await until(25.0, func() -> bool: return near(k, bait.global_position, 2.0)), "round an overhang (%s)" % k.global_position.snappedf(0.1))
	k.queue_free()

	print("a glass skirt")
	pillar(Vector3(0, 6, -6), Vector3(1.5, 4, 1.5))
	skirt(c.world, Vector3(0, 5, -6), 1.5, 1.2)
	await settle(c.world)
	bait.global_position = Vector3(0, 10.0, -6)
	k = climber(Vector3(0, 2.6, -2.5))
	var fell := [false]
	check(await until(60.0, func() -> bool:
		fell[0] = fell[0] or k.mode == Climber.LOOSE
		return near(k, bait.global_position, 2.0)), "it falls off the glass, then chews through within a minute (%s)" % k.global_position.snappedf(0.1))
	check(fell[0], "it did fall off")
	k.queue_free()

	print("another climber")
	var dummy := climber(Vector3(-3, 2.7, 5))
	dummy.freeze = true
	dummy.set_physics_process(false)
	bait.global_position = Vector3(-7, 2.0, 5)
	pillar(Vector3(-5, 4.0, 5), Vector3(0.5, 2.0, 2.5)) # a wall between, so the way is over the other climber
	pillar(Vector3(-5, 2.5, 5), Vector3(0.5, 0.5, 2.5))
	await settle(c.world)
	k = climber(Vector3(-1, 2.7, 5))
	check(await until(20.0, func() -> bool: return near(k, bait.global_position, 2.0) or k.global_position.y > 4.5), "over another climber and the wall")
	k.queue_free()
	dummy.queue_free()

	print("the drowned foot")
	bait.global_position = Vector3(30, 6, 30)
	var foot := box(Vector3(14, 0.0, 6), 500.0, Vector3(4, 2, 4))
	foot.reparent(c.parts)
	c.bonds.set_anchored(foot, true)
	var gnaw: Array[Climber] = []
	for i in 4:
		gnaw.append(climber(Vector3(14 + i, -0.3, 9)))
	var chewed := [0]
	c.world.terrain_edited.connect(func(aabb: AABB, _r: Dictionary) -> void:
		if aabb.position.y < 0.5: chewed[0] += 1)
	await wait(20.0)
	check(chewed[0] == 0, "nothing at or under the waterline is chewed in 20 s (%d)" % chewed[0])
	for g in gnaw:
		if is_instance_valid(g):
			g.queue_free()
	foot.queue_free()

	print("moved")
	bait.global_position = Vector3(30, 6, 30)
	k = climber(Vector3(-3, 2.6, -3), true)
	await wait(1.0)
	var at := k.global_position
	c.world.explode(at + Vector3(2, 0, 0), 2.0, 1)
	await wait(0.3)
	check(k.global_position.distance_to(at) > 1.0 or k.mode == Climber.DEAD, "a blast throws it (%.1f m, %s, health %.0f)" % [k.global_position.distance_to(at), k.mode, k.health])
	k.queue_free()
	k = climber(Vector3(3, 2.6, -3), true)
	await wait(1.0)
	var slab := box(Vector3(3, 6, -3), 1000.0, Vector3(1.5, 0.5, 1.5))
	await wait(1.5)
	check(k.health < Climber.HEALTH or k.mode == Climber.DEAD, "a falling tonne hurts it (%.0f)" % k.health)
	slab.queue_free()
	if is_instance_valid(k):
		k.queue_free()

	print("the hand")
	var p := player(c, Vector3(0, 2.1, 6))
	k = climber(Vector3(0, 2.7, 3.5), true)
	await wait(0.5)
	p.look_at_point(k.global_position)
	await step(2)
	check(not p.hand.grab(), "a climber cannot be taken hold of")
	p.queue_free()
	k.queue_free()

	print("cut loose")
	var parts: Array[RigidBody3D] = []
	for i in 3:
		var b := box(Vector3(8, 3 + i * 3.0, -8), 2000.0, Vector3(3, 3, 3))
		b.reparent(c.parts)
		parts.append(b)
	await step(2)
	c.bonds.bond_all([[parts[0], parts[1]], [parts[1], parts[2]]])
	c.bonds.set_anchored(parts[0], true)
	bait.global_position = Vector3(8, 10.5, -8)
	var many: Array[Climber] = []
	for i in 30:
		var a := TAU * i / 30.0
		many.append(climber(Vector3(8 + cos(a) * 3.5, 2.6, -8 + sin(a) * 3.5)))
	await wait(6.0)
	c.bonds.unbond_pair(parts[0], parts[1])
	c.bonds.body_of(parts[1]).linear_velocity = Vector3(3, 0, 0)
	await wait(1.0)
	var bad := 0
	for m in many:
		if not is_instance_valid(m):
			continue
		if m.mode != Climber.LOOSE and m.mode != Climber.CRAWL and m.mode != Climber.SWIM and m.mode != Climber.DEAD:
			bad += 1
		if m.inside_geometry():
			bad += 1
	check(bad == 0, "30 clinging when it fell: all falling, crawling or swimming, none in a wall (%d bad)" % bad)
	for m in many:
		if is_instance_valid(m):
			m.queue_free()
	for b in parts:
		if is_instance_valid(b):
			b.queue_free()
	bait.global_position = Vector3(30, 6, 30)
	await step(2)

	print("the shove")
	p = player(c, Vector3(7.4, 2.1, 0)) # on the pad's edge
	p.active = false
	k = climber(Vector3(8.7, -0.5, 0)) # comes up the pad's side for the player
	check(await until(8.0, func() -> bool: return k.mode == Climber.CRAWL and k.global_position.distance_to(p.camera.global_position) < 2.3),
		"it climbs the pad's side to within reach (%s)" % k.global_position.snappedf(0.1))
	p.look_at_point(k.global_position)
	var shove: Shove = p.get_node(^"Shove")
	check(shove.shove() == 1, "one climber shoved")
	check(await until(0.5, func() -> bool: return k.mode == Climber.LOOSE), "knocked off its wall")
	check(shove.shove() == 0, "not again within 0.5 s")
	k.queue_free()
	p.queue_free()

	print("from height")
	pillar(Vector3(0, 17, 0), Vector3(1, 15, 1)) # 30 m above the pad
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1, -17)), Vector3(5, 1, 9), Mat.CONCRETE, true) # concrete beyond the pad's edge
	await settle(c.world)
	p = player(c, Vector3(0, 32.1, 0.5))
	p.active = false
	k = climber(Vector3(0, 32.7, -0.5), true)
	await wait(0.5)
	p.look_at_point(k.global_position)
	await wait(0.6)
	check(p.get_node(^"Shove").shove() == 1, "shoved off the top")
	check(await until(6.0, func() -> bool: return not is_instance_valid(k) or k.mode == Climber.DEAD), "a 30 m fall onto concrete kills it")
	if is_instance_valid(k):
		k.queue_free()
	k = climber(Vector3(0.5, 32.7, 0), true)
	p.global_position = Vector3(-0.5, 32.1, 0)
	await wait(0.6)
	p.look_at_point(k.global_position)
	check(p.get_node(^"Shove").shove() == 1, "shoved off the other side")
	await wait(6.0)
	check(is_instance_valid(k) and k.mode != Climber.DEAD and k.global_position.x > 8.0, "into deep water it lives (%s)" % k.global_position.snappedf(0.1))
	k.queue_free()
	p.queue_free()

	print("no pushing")
	p = player(c, Vector3(-4, 2.1, 4))
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(1.0)
	var stood := p.global_position
	k = climber(Vector3(-4, 2.7, 7), true)
	await wait(0.3)
	for i in 120:
		k.linear_velocity = Vector3(0, k.linear_velocity.y, -6.0)
		await physics_frame
	check(p.global_position.distance_to(stood) < 0.05, "a climber never moves the player (%.2f m)" % p.global_position.distance_to(stood))
	k.queue_free()
	p.queue_free()
