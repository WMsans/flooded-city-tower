# tests/run.sh contacts
# Physics that joins pieces: sparks off scraped steel, magnets of charged steel, rubber's static, ice welds, smoke
# that hides the player, and the budget that keeps a chain from running away.
extends TestLib

var c: CityWorld
var stage := 0


func piece(material: int, at: Vector3, half: Vector3) -> RigidBody3D:
	var spot := Vector3(-30 + stage * 4.0, 12.0, 30)
	stage += 1
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.25, 0.25, 0.25), material, true)
	await settle(c.world)
	var p := c.bridge.tear_box(Transform3D(Basis(), spot), half, 250)
	c.world.dig_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), 250, true)
	p.global_position = at
	return p


func frag(p: RigidBody3D) -> VoxelFragment:
	return c.bridge.fragment_of(p)


func _run() -> void:
	c = await city()

	print("sparks")
	for row: Array in [[Mat.STEEL, -6.0], [Mat.TIMBER, 0.0]]:
		c.world.build_box(Transform3D(Basis(), Vector3(0, 2.75, row[1] + 0.25)), Vector3(6, 0.75, 1.0), Mat.CONCRETE, true) # above the flood plane, under which nothing lights
	await settle(c.world)
	for row: Array in [[Mat.STEEL, -6.0], [Mat.TIMBER, 0.0]]: # a strip of dry timber set in the floor under one edge of its path
		c.world.dig_box(Transform3D(Basis(), Vector3(-1, 3.4, row[1] + 0.45)), Vector3(4.5, 0.15, 0.2), 250, true)
	await settle(c.world)
	for row: Array in [[Mat.STEEL, -6.0], [Mat.TIMBER, 0.0]]:
		c.world.build_box(Transform3D(Basis(), Vector3(-1, 3.4, row[1] + 0.45)), Vector3(4.5, 0.15, 0.2), Mat.TIMBER, true)
	await settle(c.world)
	var lit := {}
	for row: Array in [[Mat.STEEL, -6.0], [Mat.TIMBER, 0.0]]:
		var slab := await piece(row[0], Vector3(-5, 3.85, row[1]), Vector3(0.5, 0.25, 0.5))
		await rest([slab])
		var b := c.bonds.body_of(slab) if c.bonds.body_of(slab) else slab
		var burnt := false
		for i in 120: # dragged east at 4 m/s, pressed down
			await physics_frame
			b.linear_velocity = Vector3(4, minf(b.linear_velocity.y, 0.0), 0)
			b.apply_central_force(Vector3.DOWN * b.mass * 10.0)
			burnt = burnt or not c.world.get_burning_points(AABB(Vector3(-6, 3.1, row[1] + 0.15), Vector3(12, 1.1, 0.7)), 1).is_empty()
		lit[row[0]] = burnt
		slab.queue_free()
	check(lit[Mat.STEEL], "steel dragged along concrete at 4 m/s throws sparks that light the timber it passes")
	check(not lit[Mat.TIMBER], "timber does not")

	print("magnet")
	var plate := await piece(Mat.STEEL, Vector3(4, 5.5, -2.5), Vector3(0.75, 0.25, 0.75))
	plate.freeze = true
	var bar := await piece(Mat.STEEL, Vector3(4, 2.6, -2.5), Vector3(0.5, 0.25, 0.5))
	await rest([bar])
	var bar_y := bar.global_position.y
	c.world.add_element_sphere(plate.global_position, 1.2, {"charge": 1.0}, 3.0, 20.0)
	check(await until(3.0, func() -> bool: return bar.global_position.y > bar_y + 1.5), "a charged steel plate lifts a loose steel bar (%.1f m)" % (bar.global_position.y - bar_y))
	check(await until(4.0, func() -> bool: return bar.global_position.y < bar_y + 0.3), "and drops it when the charge is gone")
	plate.queue_free()
	bar.queue_free()

	print("rubber")
	var target := await piece(Mat.STEEL, Vector3(-4, 2.75, 5), Vector3(0.5, 0.5, 0.5))
	await rest([target])
	var rubber := await piece(Mat.RUBBER, Vector3(-4, 5, 5), Vector3(0.5, 0.5, 0.5))
	rubber.freeze = true
	var beyond := await piece(Mat.STEEL, Vector3(-2.95, 5, 5), Vector3(0.5, 0.5, 0.5))
	beyond.freeze = true # both held up off the floor, which would carry the charge round
	await wait(0.3)
	var most := 0.0
	c.world.add_element_sphere(rubber.global_position + Vector3(-0.5, 0, 0), 0.95, {"charge": 1.0}, 0.5, 20.0) # all of it, not the steel
	for i in 30:
		await physics_frame
		most = maxf(most, frag(beyond).get_charge())
	check(most < 0.3, "rubber blocks a charge (%.2f got through)" % most)
	check(rubber.has_meta(&"static"), "and holds what it was struck with (%.2f)" % frag(rubber).get_charge())
	beyond.queue_free() # or it is the first thing the rubber touches
	await wait(0.5)
	rubber.freeze = false # dropped onto a steel block
	most = 0.0
	for i in 90:
		await physics_frame
		most = maxf(most, frag(target).get_charge())
	check(most > 0.3, "and gives it to the next thing it touches (%.2f)" % most)
	for p in [rubber, target]:
		p.queue_free()

	print("ice weld")
	var a := await piece(Mat.TIMBER, Vector3(4, 2.6, 4), Vector3(0.5, 0.25, 0.5))
	await rest([a])
	var b2 := await piece(Mat.TIMBER, a.global_position + Vector3(0, 0.55, 0), Vector3(0.5, 0.25, 0.5))
	await rest([a, b2])
	c.world.add_element_sphere(a.global_position + Vector3(0, 0.25, 0), 1.2, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	c.world.add_element_sphere(a.global_position + Vector3(0, 0.25, 0), 1.2, {"temperature": -60.0}, 2.0, 8.0)
	check(await until(5.0, func() -> bool: return c.bonds.get_bonds(a).has(b2)), "two wet slabs frozen together weld")
	await wait(1.0) # the cold gone
	c.world.add_element_sphere(a.global_position + Vector3(0, 0.25, 0), 1.2, {"temperature": 200.0}, 6.0, 8.0)
	check(await until(8.0, func() -> bool: return not c.bonds.get_bonds(a).has(b2)), "and let go when it thaws")

	print("the Core")
	var tower := await piece(Mat.TIMBER, Vector3(-4, 2.3, -2.5), Vector3(1.5, 0.25, 1.5))
	await rest([tower])
	c.bridge.anchor(tower)
	var raft := await piece(Mat.TIMBER, tower.global_position + Vector3(0, 0.55, 0), Vector3(1.0, 0.25, 1.0))
	await rest([raft])
	var core: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	c.parts.add_child(core)
	core.global_position = raft.global_position + Vector3(0, 0.9, 0)
	await wait(1.0)
	var core_at: Vector3
	c.world.add_element_sphere(raft.global_position + Vector3(0, -0.25, 0), 1.5, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	c.world.add_element_sphere(raft.global_position + Vector3(0, -0.25, 0), 1.5, {"temperature": -60.0}, 2.0, 8.0)
	await wait(4.0)
	check(c.bonds.get_bonds(raft).has(tower), "a wet raft frosted against the tower freezes to it")
	core_at = core.global_position # settled, and frozen in
	var rb := c.bonds.body_of(raft) if c.bonds.body_of(raft) else raft
	rb.apply_central_impulse(Vector3(1, 0, 0) * rb.mass * 3.0)
	await wait(1.0)
	check(core.global_position.distance_to(core_at) < 0.05, "frozen to the tower, a raft's Core still cannot be moved (%.2f m)" % core.global_position.distance_to(core_at))

	core.queue_free()
	print("smoke")
	var player: Player = await player(c, Vector3(-1, 3, 3))
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	_root.add_child(k)
	k.global_position = Vector3(-6, 2.7, 3)
	check(await until(2.0, func() -> bool: return k.target == player), "a climber goes for the player it sees")
	for i in 8:
		Haze.add(Vector3(-3.5, 3.0, 1.5 + i * 0.5), 1.5, 4.0)
	check(await until(2.0, func() -> bool: return k.target != player), "and loses it behind smoke")
	k.queue_free()
	player.queue_free()

	print("weld cost")
	var spots: Array[Vector3] = []
	for i in 200:
		var at := Vector3(-30 + (i % 20) * 3.0, 12.0, 20 + (i / 20) * 3.0)
		c.world.build_box(Transform3D(Basis(), at), Vector3(0.75, 0.75, 0.75), Mat.TIMBER, true)
		spots.append(at)
	await settle(c.world)
	var cold_ones: Array[RigidBody3D] = []
	for at in spots:
		var p := c.bridge.tear_box(Transform3D(Basis(), at), Vector3(0.5, 0.5, 0.5), 250)
		c.world.dig_box(Transform3D(Basis(), at), Vector3(1, 1, 1), 250, true)
		if p:
			p.global_position = at + Vector3(0, 10, 0) # in the air, apart: none touch
			p.freeze = true
			cold_ones.append(p)
			c.world.add_element_sphere(p.global_position, 0.9, {"temperature": -60.0}, 4.0, 8.0)
	await wait(4.0)
	var fw2 := c.get_node(^"FreezeWeld") as FreezeWeld
	var worst := 0
	for i in 3:
		fw2._clock = 0.0
		var t0 := Time.get_ticks_usec()
		fw2._physics_process(0.0)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
	check(worst <= 8000, "200 frosted pieces apart: a weld look costs %.1f ms (at most 8)" % (worst / 1000.0))
	for p in cold_ones:
		p.queue_free()

	print("budget")
	var done: Array[int] = [0]
	var t0 := Time.get_ticks_msec()
	for i in 500:
		Budget.ask(&"blast", func() -> void: done[0] += 1)
	await wait(2.5)
	check(done[0] <= 60, "500 blasts asked at once: at most 20 a second (%d in 2.5 s)" % done[0])
	check(await until(30.0, func() -> bool: return done[0] == 500), "and every one is delivered (%d in %.0f s)" % [done[0], (Time.get_ticks_msec() - t0) / 1000.0])
