# tests/run.sh climbers
# Climbers: up any wall that is not slick, round overhangs, moved by everything that moves things, never held by the
# hand, and never left inside a wall. The chewers among them bite through what stands in their way (never steel, never
# the drowned foot of a tower, never what holds much up). A dead one leaves floating fuel.
extends TestLib

var c: CityWorld
var bait: Player ## a player that stands still where it is put: what the climbers seek


func climber(at: Vector3, idle := false, role: StringName = &"climber") -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = idle
	k.role = role
	_root.add_child(k)
	k.global_position = at
	return k


func pillar(at: Vector3, half: Vector3, material := Mat.CONCRETE) -> void:
	c.world.build_box(Transform3D(Basis(), at), half, material, true)


## A closed box round the bait's feet at `at`: inside 3 x 2.5 x 3 m, walls half a metre of `material`.
func seal(at: Vector3, material: int) -> void:
	c.world.dig_box(Transform3D(Basis(), at + Vector3(0, 1.75, 0)), Vector3(2.25, 1.5, 2.25), 250, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 1.5, 0)), Vector3(2, 1.5, 2), material, true)
	c.world.dig_box(Transform3D(Basis(), at + Vector3(0, 1.25, 0)), Vector3(1.5, 1.25, 1.5), 250, true)


## Solid grid points in the box of `half` round `at`: what a bite takes from, a count goes down.
func solid(at: Vector3, half: Vector3) -> int:
	var n := 0
	var lo := Vector3i(((at - half) / 0.5).floor())
	var hi := Vector3i(((at + half) / 0.5).ceil())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if c.world.get_density(Vector3(x, y, z) * 0.5) > 0.5:
					n += 1
	return n


## A one-cell rubble neck on the ground at `at` holding a steel block of `half`, the bait beyond it.
func neck(at: Vector3, half: Vector3) -> void:
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 0.75, 0)), Vector3(0.25, 0.75, 0.25), Mat.RUBBLE, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 1.5 + half.y, 0)), half, Mat.STEEL, true)


func chewing() -> void:
	var at := Vector3(-30, 3, -30) # the top of a block standing out of the sea
	c.world.build_box(Transform3D(Basis(), at - Vector3(0, 7.5, 0)), Vector3(6, 7.5, 6), Mat.CONCRETE, true)
	seal(at, Mat.RUBBLE)
	await settle(c.world)
	bait.global_position = at
	var centre := at + Vector3(0, 1.75, 0)
	var half := Vector3(2.25, 1.5, 2.25)

	print("a climber never chews")
	var whole := solid(centre, half)
	var k := climber(at + Vector3(2.7, 0.6, 0))
	await wait(14.0)
	check(solid(centre, half) == whole, "14 s stalled at a rubble wall, nothing bitten (%d of %d)" % [solid(centre, half), whole])
	k.queue_free()

	print("a chewer")
	k = climber(at + Vector3(2.7, 0.6, 0), false, &"chewer")
	check(await until(2.0, func() -> bool: return solid(centre, half) < whole), "it chews rubble within 2 s (%d of %d)" % [solid(centre, half), whole])
	k.queue_free()

	print("on the roof over them")
	k = climber(at + Vector3(0, 3.6, 0), false, &"chewer")
	whole = solid(centre, half)
	check(await until(2.0, func() -> bool: return solid(centre, half) < whole), "it chews down through the roof (%d of %d)" % [solid(centre, half), whole])
	k.queue_free()

	print("steel")
	seal(at, Mat.STEEL)
	await settle(c.world)
	whole = solid(centre, half)
	k = climber(at + Vector3(2.7, 0.6, 0), false, &"chewer")
	await wait(30.0)
	check(solid(centre, half) == whole, "a steel wall never, in 30 s (%d of %d)" % [solid(centre, half), whole])
	k.queue_free()
	c.world.dig_box(Transform3D(Basis(), centre), half + Vector3(0, 0.1, 0), 250, true)

	print("what holds much up")
	for big: bool in [false, true]:
		var by := at + Vector3(0, 0, 4.0 if big else -4.0)
		neck(by, Vector3(1.5, 1.25, 1.5) if big else Vector3(0.5, 0.5, 0.5))
		await settle(c.world)
		bait.global_position = by + Vector3(-2.5, 0, 0)
		k = climber(by + Vector3(0.9, 0.6, 0), false, &"chewer")
		var bitten := await until(6.0, func() -> bool: return c.world.get_density(by + Vector3(0, 0.5, 0)) < 0.5)
		if big:
			check(not bitten, "never the one cell holding a 20 m3 build up")
		else:
			check(bitten, "but it does bite through the neck under 1 m3")
		k.queue_free()
	bait.global_position = Vector3(30, 6, 30)


## A bite needs a clear way: a deck or a sprayed wall between keeps them off.
func through_a_deck() -> void:
	print("through a deck")
	var at := Vector3(-30, 20, 0)
	c.world.build_box(Transform3D(Basis(), at), Vector3(2, 0.25, 2), Mat.TIMBER, true)
	await settle(c.world)
	bait.health = 100.0
	bait.state = Player.WALK
	bait.global_position = at + Vector3(0, 0.25, 0)
	var k := climber(at + Vector3(0, -0.75, 0), true)
	k.freeze = true
	k.set_physics_process(false)
	await step(2)
	k.target = bait
	k._bite(1.0)
	check(bait.health == 100.0, "none from under the deck they stand on (%.0f)" % bait.health)
	k.global_position = bait.global_position + Vector3(1.0, 0.45, 0)
	await step(2)
	k._bite(1.0)
	check(is_equal_approx(bait.health, 100.0 - Mutant.BITE), "and one from beside them on it (%.0f)" % bait.health)
	k.queue_free()

	print("out from under it")
	bait.health = 100.0
	bait.global_position = at + Vector3(0, 0.25, 0)
	k = climber(at + Vector3(0.2, -0.7, 0))
	k.normal = Vector3.DOWN # it came up under the deck, off no wall
	k.mode = Climber.CRAWL
	check(await until(8.0, func() -> bool: return k.global_position.y > at.y + 0.25 and near(k, bait.global_position, 1.5)),
		"it finds the edge and comes up (%s)" % k.global_position.snappedf(0.1))
	k.queue_free()
	bait.health = 100.0
	bait.global_position = Vector3(30, 6, 30)
	c.world.dig_box(Transform3D(Basis(), at), Vector3(2.5, 0.75, 2.5), 250, true)


## Up out of the water beneath a raft, as the swarm brings them: out to its side, up that, and onto the deck.
func aboard() -> void:
	print("aboard a raft")
	var spot := Vector3(-20, 40, 20) # up in the air, clear of every other test's build
	c.world.build_box(Transform3D(Basis(), spot), Vector3(1.75, 0.5, 1.75), Mat.TIMBER, true)
	await settle(c.world)
	var raft := c.bodies.tear_box(Transform3D(Basis(), spot), Vector3(1.5, 0.25, 1.5), 250)
	c.world.dig_box(Transform3D(Basis(), spot), Vector3(2, 1, 2), 250, true)
	raft.global_position = Vector3(40, 0.3, -20)
	await wait(2.0)
	var rider := player(c, raft.global_position + Vector3(0, 0.8, 0))
	rider.intent = {"move": Vector2.ZERO, "jump": false}
	await until(2.0, func() -> bool: return rider.floor_collider() == raft)
	check(rider.floor_collider() == raft, "a player stands on a raft")
	var k := climber(raft.global_position + Vector3(0.4, -1.5, 0.3)) # beneath it
	var hurt_from := [INF, 0.0] # the deck's height when first bitten, and the climber's then
	rider.health_changed.connect(func(_h: float) -> void:
		if hurt_from[0] == INF:
			hurt_from[0] = raft.global_position.y
			hurt_from[1] = k.global_position.y, CONNECT_ONE_SHOT)
	check(await until(30.0, func() -> bool: return rider.health < 100.0), "it gets to them within 30 s (%s, %s)" % [k.global_position.snappedf(0.1), k.mode])
	check(hurt_from[1] > hurt_from[0], "biting from on the deck, not through it (%.1f over the raft's %.1f)" % [hurt_from[1], hurt_from[0]])
	k.queue_free()
	rider.queue_free()
	raft.queue_free()


func set_back() -> void:
	var at := Vector3(30, 2, -30) # open floor standing out of the sea
	c.world.build_box(Transform3D(Basis(), at - Vector3(0, 1.5, 0)), Vector3(9, 1.5, 9), Mat.CONCRETE, true)
	await settle(c.world)
	bait.health = 100.0
	bait.state = Player.WALK

	print("slower")
	bait.global_position = at + Vector3(-8, 0, 0)
	var quick := climber(at + Vector3(8, 0.6, -2))
	var slow := climber(at + Vector3(8, 0.6, 2), false, &"chewer")
	await wait(0.5)
	var from := [quick.global_position, slow.global_position]
	await wait(1.0)
	var ran: float = quick.global_position.distance_to(from[0])
	var went: float = slow.global_position.distance_to(from[1])
	check(went > 2.0 and went < ran * 0.8, "a chewer crawls slower than a climber (%.1f m to %.1f m in 1 s)" % [went, ran])
	quick.queue_free()
	slow.queue_free()

	print("a roof set back")
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 2, 0)), Vector3(5, 2, 5), Mat.CONCRETE, true)
	await settle(c.world)
	bait.global_position = at + Vector3(0, 4, 0)
	var centre := at + Vector3(0, 2.25, 0)
	var half := Vector3(5.25, 2, 5.25)
	var whole := solid(centre, half)
	var k := climber(at + Vector3(6.5, 0.6, 0), false, &"chewer")
	var there := await until(8.0, func() -> bool: return near(k, bait.global_position, 2.0))
	check(there and solid(centre, half) == whole, "up to them without a bite (%s, %d of %d)" % [k.global_position.snappedf(0.1), solid(centre, half), whole])
	k.queue_free()
	bait.global_position = Vector3(30, 6, 30)


func tall_wall() -> void:
	var at := Vector3(-30, 4, 30) # the floor of a hollow room, the tower going on 9 m above it
	c.world.build_box(Transform3D(Basis(), Vector3(at.x, 0.5, at.z)), Vector3(3, 14.5, 3), Mat.RUBBLE, true)
	c.world.dig_box(Transform3D(Basis(), at + Vector3(0, 1.25, 0)), Vector3(1.5, 1.25, 1.5), 250, true)
	await settle(c.world)
	for from: float in [-0.4, 9.0]: # up out of the water past the room, and already on the wall above it
		print("a room in a tower, a chewer from y %.1f" % from)
		bait.health = 100.0
		bait.state = Player.WALK
		bait.global_position = at
		var k := climber(Vector3(at.x + 3.45, from, at.z), false, &"chewer")
		if from > 0.0: # it holds the face already
			k.normal = Vector3.RIGHT
			k.mode = Climber.CRAWL
		check(await until(40.0, func() -> bool: return near(k, at, 1.3)), "it chews through to them (%s)" % k.global_position.snappedf(0.1))
		k.queue_free()
		c.world.build_box(Transform3D(Basis(), Vector3(at.x, 0.5, at.z)), Vector3(3, 14.5, 3), Mat.RUBBLE, true) # whole again
		c.world.dig_box(Transform3D(Basis(), at + Vector3(0, 1.25, 0)), Vector3(1.5, 1.25, 1.5), 250, true)
		await settle(c.world)
	bait.global_position = Vector3(30, 6, 30)


## Steel it cannot bite is gone over, and it only lets go from a height it survives.
func no_way_through() -> void:
	var at := Vector3(30, 2, 30) # open floor standing out of the sea
	c.world.build_box(Transform3D(Basis(), at - Vector3(0, 1.5, 0)), Vector3(9, 1.5, 9), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 3, 0)), Vector3(0.5, 3, 4), Mat.STEEL, true) # 6 m, open top
	await settle(c.world)
	print("a steel wall in the way")
	bait.health = 100.0
	bait.state = Player.WALK
	bait.global_position = at + Vector3(-3, 0, 0)
	var k := climber(at + Vector3(3, 0.6, 0), false, &"chewer")
	check(await until(20.0, func() -> bool: return near(k, bait.global_position, 1.3)), "a chewer goes over it (%s)" % k.global_position.snappedf(0.1))
	k.queue_free()

	print("high up")
	c.world.dig_box(Transform3D(Basis(), at + Vector3(0, 3, 0)), Vector3(0.5, 3, 4), 250, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(0, 10, 0)), Vector3(1.5, 10, 1.5), Mat.STEEL, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(3.5, 0.25, 0)), Vector3(2, 0.25, 2), Mat.STEEL, true) # the worst to land on
	await settle(c.world)
	bait.health = 100.0
	bait.state = Player.WALK
	bait.global_position = at + Vector3(2.5, 0.5, 0) # at its foot
	k = climber(at + Vector3(1.95, 18, 0), false, &"chewer")
	k.normal = Vector3.RIGHT
	k.mode = Climber.CRAWL
	await until(20.0, func() -> bool: return near(k, bait.global_position, 1.3) or k.health < Climber.HEALTH)
	await wait(1.0)
	check(k.health == Climber.HEALTH and near(k, bait.global_position, 2.0), "a chewer 18 m up comes down onto steel unhurt (health %.0f, %s)" % [k.health, k.global_position.snappedf(0.1)])
	k.queue_free()
	bait.global_position = Vector3(30, 6, 30)


func kills_pay() -> void:
	print("kills pay")
	for n in c.debris.get_children():
		n.free()
	var k := climber(Vector3(20, -0.5, 20), true)
	await wait(0.5)
	k.hurt(Climber.HEALTH, &"blow")
	await wait(3.0)
	var fuel := c.debris.get_children().filter(func(n: Node) -> bool: return n.get_meta(&"material_id", -1) == Mat.FUEL)
	check(fuel.size() == 3, "a dead climber leaves 3 fuel shards (%d)" % fuel.size())
	check(fuel.all(func(n: RigidBody3D) -> bool: return absf(n.global_position.y - c.flood.level) < 0.6),
		"and they float (%s)" % [fuel.map(func(n: RigidBody3D) -> float: return snappedf(n.global_position.y, 0.01))])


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
	k = climber(Vector3(0, 2.6, -2.5), false, &"chewer")
	check(await until(60.0, func() -> bool: return near(k, bait.global_position, 2.0)), "a chewer gets through the glass within a minute (%s)" % k.global_position.snappedf(0.1))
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
	foot.freeze = true
	var gnaw: Array[Climber] = []
	for i in 4:
		gnaw.append(climber(Vector3(14 + i, -0.3, 9), false, &"chewer"))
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

	print("cut loose")
	var block := box(Vector3(8, 6.0, -8), 2000.0, Vector3(3, 9, 3))
	block.reparent(c.parts)
	block.freeze = true
	await step(2)
	bait.global_position = Vector3(8, 10.5, -8)
	var many: Array[Climber] = []
	for i in 30:
		var a := TAU * i / 30.0
		many.append(climber(Vector3(8 + cos(a) * 3.5, 2.6, -8 + sin(a) * 3.5)))
	await wait(6.0)
	block.freeze = false
	block.linear_velocity = Vector3(3, 0, 0)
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
	if is_instance_valid(block):
		block.queue_free()
	bait.global_position = Vector3(30, 6, 30)
	await step(2)

	print("from height")
	pillar(Vector3(0, 17, 0), Vector3(1, 15, 1)) # 30 m above the pad
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1, -17)), Vector3(5, 1, 9), Mat.CONCRETE, true) # concrete beyond the pad's edge
	await settle(c.world)
	k = climber(Vector3(0, 32.7, -0.5), true)
	await wait(0.5)
	k.knock()
	k.linear_velocity = Vector3(0, 2, -5)
	check(await until(6.0, func() -> bool: return not is_instance_valid(k) or k.mode == Climber.DEAD), "a 30 m fall onto concrete kills it")
	if is_instance_valid(k):
		k.queue_free()
	k = climber(Vector3(0.5, 32.7, 0), true)
	await wait(0.5)
	k.knock()
	k.linear_velocity = Vector3(6, 2, 0)
	await wait(6.0)
	check(is_instance_valid(k) and k.mode != Climber.DEAD and k.global_position.x > 8.0, "into deep water it lives (%s)" % k.global_position.snappedf(0.1))
	k.queue_free()

	print("no pushing")
	var p := player(c, Vector3(-4, 2.1, 4))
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

	await chewing()
	await set_back()
	await tall_wall()
	await no_way_through()
	await kills_pay()
	await through_a_deck()
	await aboard()
