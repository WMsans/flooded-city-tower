# tests/run.sh chem_body
# States on bodies: burning, wet, charged and frozen, meeting each other and the voxels a body touches, both ways.
extends TestLib

var c: CityWorld


func climber(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = at
	return k


func states(b: ChemBody) -> String:
	return "burning %.2f wet %.2f charged %.2f frozen %.2f" % [b.burning, b.wet, b.charged, b.frozen]


func _run() -> void:
	c = await city()

	print("meeting on one body")
	var k := climber(Vector3(-5, 2.7, -5))
	await step(3)
	var b: ChemBody = k.chem
	check(b != null and b.wet > 0.95, "a climber comes wet (%s)" % states(b))
	var crate := box(Vector3(-4.3, 2.3, -5), 20.0, Vector3(0.5, 0.5, 0.5)) # on the ground beside it: on its head, it slid off
	await rest([crate])
	var crate_y := crate.global_position.y
	var hp := k.health
	b.wet = 1.0
	b.burning = 0.0
	b.add(&"burning", 1.0)
	check(is_zero_approx(b.burning) and is_zero_approx(b.wet), "wet and burning cancel (%s)" % states(b))
	var top := crate_y
	for i in 30:
		await physics_frame
		top = maxf(top, crate.global_position.y)
	check(top > crate_y + 0.3, "in a burst of steam that throws a crate up (%.2f m)" % (top - crate_y))
	check(k.health < hp, "and scalds (%.0f)" % k.health)
	b.wet = 0.0 # the steam wets the ground, and the body takes that up: start each meeting clean
	b.burning = 0.0
	b.frozen = 0.0
	b.add(&"burning", 1.0)
	b.add(&"frozen", 0.6)
	check(is_equal_approx(b.burning, 0.4) and is_zero_approx(b.frozen) and b.wet > 0.5, "burning and frozen cancel into wet (%s)" % states(b))
	b.wet = 0.5
	b.burning = 0.0
	b.frozen = 0.0
	b.add(&"frozen", 0.3)
	check(is_equal_approx(b.frozen, 0.6) and is_equal_approx(b.wet, 0.2), "on a wet body frost goes twice as deep (%s)" % states(b))
	k.queue_free()
	crate.queue_free()

	print("bodies and voxels")
	c.world.build_box(Transform3D(Basis(), Vector3(4, 2.5, -5)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(4, 2.5, 3)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(Vector3(4, 3, 3), 2.0, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	var dry := climber(Vector3(4, 3.7, -5))
	var wet := climber(Vector3(4, 3.7, 3))
	await step(3)
	for one in [dry, wet]:
		one.chem.wet = 0.0
		one.chem.burning = 1.0
	check(await until(4.0, func() -> bool: return c.world.get_chemistry(Vector3(4, 2.9, -5)).burning), "a burning climber lights the dry timber it is on")
	await wait(1.0)
	check(not c.world.get_chemistry(Vector3(4, 2.9, 3)).burning, "not the wet")
	dry.queue_free()
	wet.queue_free()
	var cold_on := climber(Vector3(-4, 2.7, 4))
	await step(3)
	c.world.add_element_sphere(cold_on.global_position + Vector3.DOWN * 0.7, 1.0, {"temperature": -60.0}, 4.0, 8.0)
	check(await until(4.0, func() -> bool: return cold_on.chem.frozen > 0.3), "frosted ground chills what stands on it (%s)" % states(cold_on.chem))
	cold_on.queue_free()

	print("charge through a crowd")
	var row: Array[Climber] = []
	for i in 5:
		row.append(climber(Vector3(-6 + i * 0.7, 2.7, 0)))
	var drys: Array[Climber] = []
	for i in 3:
		drys.append(climber(Vector3(-6 + i * 0.7, 2.7, 6)))
	await step(3)
	for d in drys:
		d.chem.wet = 0.0
	row[0].chem.add(&"charged", 1.0)
	drys[0].chem.add(&"charged", 1.0)
	check(await until(2.0, func() -> bool: return row[4].mode == Climber.STUNNED), "charge runs through five touching wet climbers to the last")
	check(drys[2].mode != Climber.STUNNED and drys[2].chem.charged < 0.1, "not through dry ones")
	for r in row + drys:
		r.queue_free()

	print("thrown states")
	var ice := climber(Vector3(0, 2.7, -6))
	await step(3)
	ice.chem.add(&"frozen", 1.0)
	ice.chem.add(&"frozen", 1.0)
	await step(3)
	check(ice.mode == Climber.STUNNED and ice.statue, "frozen through, a climber is a statue")
	var wall := Vector3(0, 3.5, -10)
	c.world.build_box(Transform3D(Basis(), wall), Vector3(2, 1.5, 0.5), Mat.CONCRETE, true)
	await settle(c.world)
	ice.knock()
	ice.linear_velocity = Vector3(0, 1, -14)
	check(await until(2.0, func() -> bool: return not is_instance_valid(ice) or ice.mode == Climber.DEAD), "thrown at a wall, it shatters")
	c.world.build_box(Transform3D(Basis(), Vector3(-6, 2.5, -9)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	var torch := climber(Vector3(-6, 5, -3))
	await step(3)
	torch.chem.wet = 0.0
	torch.chem.burning = 1.0
	torch.knock()
	torch.linear_velocity = Vector3(0, 3, -5)
	check(await until(5.0, func() -> bool: return c.world.get_chemistry(Vector3(-6, 2.9, -9)).burning), "thrown burning, it lights where it lands")

	print("settling")
	var bodies: Array[ChemBody] = [] # devices held in the air: they cannot die of it, as a climber would
	for at in [Vector3(6, 6, 6), Vector3(6, 6, 6.65), Vector3(6, 6, -2), Vector3(6, 6, -1.35)]:
		var dv: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
		c.parts.add_child(dv)
		dv.global_position = at
		dv.freeze = true
		bodies.append(dv.get_node(^"Chem"))
	await step(3)
	bodies[0].burning = 1.0
	bodies[2].add(&"frozen", 1.0)
	await wait(15.0)
	check(bodies[0].burning < 0.3 and bodies[1].burning < 0.3, "two burning bodies side by side burn out (%.2f, %.2f)" % [bodies[0].burning, bodies[1].burning])
	check(bodies[2].frozen < 0.8 and bodies[3].frozen < 0.8, "two frozen bodies side by side thaw (%.2f, %.2f)" % [bodies[2].frozen, bodies[3].frozen])
	for bd in bodies:
		bd.body.queue_free()
	var shocks: Array[RigidBody3D] = []
	for x in [6.0, 6.75]:
		var sh: RigidBody3D = DeviceTable.scene(&"shock").instantiate()
		c.parts.add_child(sh)
		sh.global_position = Vector3(x, 6, 2)
		sh.freeze = true
		shocks.append(sh)
	await step(3)
	for sh in shocks:
		(sh.get_node(^"Chem") as ChemBody).wet = 1.0
	(shocks[0].get_node(^"Chem") as ChemBody).add(&"charged", 1.0)
	await wait(4.0)
	var q0 := (shocks[0].get_node(^"Chem") as ChemBody).charged
	var q1 := (shocks[1].get_node(^"Chem") as ChemBody).charged
	check(q0 < 0.3 and q1 < 0.3 and not DeviceTable.device(shocks[0]).active, "two wet shock emitters, switched off, let a charge go (%.2f, %.2f)" % [q0, q1])
	for sh in shocks:
		sh.queue_free()

	print("cost")
	var crowd: Array[Climber] = []
	for i in 100:
		crowd.append(climber(Vector3(-7 + (i % 10) * 1.5, 2.7, -7 + (i / 10) * 1.5)))
	await wait(1.0)
	var total := 0
	for i in 60:
		await physics_frame
		total += ChemBody.last_usec
	check(total / 60.0 <= 1000.0, "100 bodies: %.2f ms a frame on their states" % (total / 60000.0))
