# tests/run.sh water
# The flood: what floats and what sinks, a raft under way, nothing that lifts the Core, and a tower's drowned foot
# culled without the rest of it moving.
extends TestLib

var c: CityWorld
const SEA := Vector3(16, 0, 0) ## open water by the foundation


## A part of `material`, torn from a block built on the foundation and set down at `at`.
func piece(material: int, half: Vector3, at: Vector3) -> RigidBody3D:
	var spot := Vector3(-4, 2.0 + half.y + 0.5, -4)
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), material, true)
	await settle(c.world)
	var p := c.bridge.tear_box(Transform3D(Basis(), spot), half, 250)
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

	print("under way")
	var fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	c.parts.add_child(fan)
	fan.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), raft.global_position + Vector3(-0.6, 0.75, 0)) # thrust along its -Z: +X, out to sea
	await step(2)
	c.bonds.bond(fan, raft)
	DeviceTable.device(fan).active = true
	var fastest := [0.0]
	var t_end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < t_end and is_instance_valid(raft):
		var rb := c.bonds.body_of(raft)
		fastest[0] = maxf(fastest[0], Vector2(rb.linear_velocity.x, rb.linear_velocity.z).length())
		await physics_frame
	check(is_instance_valid(raft), "the raft is still there")
	check(fastest[0] >= 3.0, "one fan drives the raft at 3 m/s within 10 s (%.1f)" % fastest[0])
	DeviceTable.device(fan).active = false
	c.bonds.unbond(fan)
	fan.queue_free()
	await wait(2.0)
	var balloons: Array[RigidBody3D] = []
	for i in 2:
		var b: RigidBody3D = DeviceTable.scene(&"balloon").instantiate()
		c.parts.add_child(b)
		b.global_position = c.bonds.get_part_transform(raft).origin + Vector3(i * 1.2 - 0.6, 0.55, 0)
		balloons.append(b)
	await step(2)
	c.bonds.bond_all([[balloons[0], raft], [balloons[1], raft]])
	for b in balloons:
		DeviceTable.device(b).active = true
	var lifted := await until(8.0, func() -> bool:
		return c.bonds.get_part_transform(raft).origin.y - 0.25 > 0.5)
	check(lifted, "two balloons lift it clear")
	for b in balloons:
		b.queue_free()
	raft.queue_free()

	print("the Core")
	var float_raft := await piece(Mat.TIMBER, Vector3(1, 0.25, 1), SEA + Vector3(0, 1, 8))
	await wait(3.0)
	var core: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	_root.add_child(core)
	core.global_position = float_raft.global_position + Vector3(0, 1.0, 0)
	check(await until(10.0, func() -> bool: return core.global_position.y < -12.0), "set on a floating raft, the Core goes to the bed (%.1f)" % core.global_position.y)
	check(float_raft.global_position.y < -10.0, "and the raft with it, holding nothing up (%.1f)" % float_raft.global_position.y)
	core.queue_free()
	var glued := await piece(Mat.TIMBER, Vector3(1, 0.25, 1), SEA + Vector3(0, 1, -8))
	await wait(3.0)
	core = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	_root.add_child(core)
	core.global_position = glued.global_position + Vector3(0, 0.85, 0)
	c.bonds.bond(glued, core)
	check(await until(10.0, func() -> bool: return c.bonds.get_part_transform(glued).origin.y < -10.0), "glued to a loose raft, both sink (%.1f)" % c.bonds.get_part_transform(glued).origin.y)
	core.queue_free()

	print("culling")
	var tower: Array[RigidBody3D] = []
	for i in 10: # 2 m storeys from the foundation up: [2, 4], [4, 6] ... [20, 22]
		tower.append(box(Vector3(-5, 3 + i * 2.0, 5), 400.0, Vector3(2, 2, 2)))
		tower[-1].reparent(c.parts) # before welding: a welded part may not leave the tree
	await step(2)
	var pairs := []
	for i in 9:
		pairs.append([tower[i], tower[i + 1]])
	c.bonds.bond_all(pairs)
	c.bonds.set_anchored(tower[0], true)
	await wait(0.5)
	var before := tower.map(func(t: RigidBody3D) -> Vector3: return c.bonds.get_part_transform(t).origin)
	var cull: TowerCull = c.get_node("TowerCull")
	c.flood.level = 13.0
	var removed := cull.sweep()
	await step(3)
	check(c.bonds.is_anchored(tower[5]) and tower[5].freeze, "the storey across the waterline is pinned itself (12-14)")
	check(removed >= 1 and not is_instance_valid(tower[0]), "the storey wholly 8 m under the water is gone (and what sank before: %d)" % removed)
	check(is_instance_valid(tower[1]), "the next one, reaching within 8 m, stays")
	await wait(1.0)
	var still := true
	for i in range(1, 10):
		still = still and c.bonds.get_part_transform(tower[i]).origin.distance_to(before[i]) < 0.01
	check(still, "nothing of the rest moved")
	var docked := box(Vector3(-3, 13.0, 5), 200.0, Vector3(2, 1, 2)) # docked beside it, across the waterline
	docked.reparent(c.parts)
	await step(2)
	c.bonds.bond(docked, tower[5])
	cull.sweep()
	await step(3)
	check(c.bonds.is_anchored(docked), "a raft glued to the tower across the waterline is pinned with it")
	c.bonds.unbond_pair(docked, tower[5]) # undocked
	await wait(1.5)
	check(not c.bonds.is_anchored(docked) and not docked.freeze, "undocked, the raft is let go of its pin")
	docked.queue_free()
	c.bonds.unbond_pair(tower[7], tower[8])
	c.bonds.body_of(tower[8]).linear_velocity = Vector3(4, 0, 0) # unglued, a stacked top still sits there: shove it off
	await wait(1.0)
	check(c.bonds.get_part_transform(tower[9]).origin.y < before[9].y - 0.5, "cut above the water, the top falls")
	check(c.bonds.get_part_transform(tower[7]).origin.distance_to(before[7]) < 0.01, "and only the top")
	var deep := box(Vector3(20, -9, 0), 50.0, Vector3(1, 1, 1))
	deep.freeze = true
	deep.reparent(c.parts)
	deep.set_meta(&"tk_held", 1.0)
	cull.sweep()
	await step(2)
	check(is_instance_valid(deep), "a part in someone's hand is not removed")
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
