# tests/run.sh chem_body
# States on bodies: burning, wet, charged and frozen, meeting each other and the voxels a body touches, both ways.
extends TestLib

var c: CityWorld


func chem_box(at: Vector3) -> ChemBody:
	var dv := box(at, 10.0, Vector3(0.5, 0.5, 0.5))
	dv.freeze = true
	var cb := ChemBody.new()
	cb.name = &"Chem"
	cb.city = c
	dv.add_child(cb)
	return cb


func states(b: ChemBody) -> String:
	return "burning %.2f wet %.2f charged %.2f frozen %.2f" % [b.burning, b.wet, b.charged, b.frozen]


func _run() -> void:
	c = await city()
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)
	await settle(c.world)

	print("meeting on one body")
	var p := player(c, Vector3(-5, 2.05, -5))
	p.active = false
	await step(3)
	var b: ChemBody = p.chem
	b.city = c
	var crate := box(Vector3(-4.3, 2.3, -5), 20.0, Vector3(0.5, 0.5, 0.5))
	await rest([crate])
	var crate_y := crate.global_position.y
	var hp := p.health
	b.wet = 1.0
	b.burning = 0.0
	b.add(&"burning", 1.0)
	check(is_zero_approx(b.burning) and is_zero_approx(b.wet), "wet and burning cancel (%s)" % states(b))
	var top := crate_y
	for i in 30:
		await physics_frame
		top = maxf(top, crate.global_position.y)
	check(top > crate_y + 0.3, "in a burst of steam that throws a crate up (%.2f m)" % (top - crate_y))
	check(is_equal_approx(p.health, hp), "without scalding (%.0f)" % p.health)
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
	p.queue_free()
	crate.queue_free()

	print("bodies and voxels")
	c.world.build_box(Transform3D(Basis(), Vector3(4, 2.5, -5)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(4, 2.5, 3)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(Vector3(4, 3, 3), 2.0, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	var dry := chem_box(Vector3(4, 3.5, -5))
	var wet := chem_box(Vector3(4, 3.5, 3))
	await step(3)
	for one in [dry, wet]:
		one.wet = 0.0
		one.burning = 1.0
	check(await until(4.0, func() -> bool: return c.world.get_chemistry(Vector3(4, 2.9, -5)).burning), "a burning body lights the dry timber it is on")
	await wait(1.0)
	check(not c.world.get_chemistry(Vector3(4, 2.9, 3)).burning, "not the wet")
	dry.body.queue_free()
	wet.body.queue_free()
	var cold_on := chem_box(Vector3(-4, 2.5, 4))
	await step(3)
	c.world.add_element_sphere(cold_on.body.global_position + Vector3.DOWN * 0.7, 1.0, {"temperature": -60.0}, 4.0, 8.0)
	check(await until(4.0, func() -> bool: return cold_on.frozen > 0.3), "frosted ground chills what stands on it (%s)" % states(cold_on))
	cold_on.body.queue_free()

	print("charge through a crowd")
	var row: Array[ChemBody] = []
	for i in 5:
		var cb := chem_box(Vector3(-6 + i * 0.7, 2.5, 0))
		cb.wet = 1.0
		row.append(cb)
	var drys: Array[ChemBody] = []
	for i in 3:
		drys.append(chem_box(Vector3(-6 + i * 0.7, 2.5, 6)))
	await step(3)
	row[0].add(&"charged", 1.0)
	drys[0].add(&"charged", 1.0)
	check(await until(2.0, func() -> bool: return row[4].charged > 0.5), "charge runs through five touching wet bodies to the last")
	check(drys[2].charged < 0.1, "not through dry ones")
	for r in row + drys:
		r.body.queue_free()

	print("settling")
	var bodies: Array[ChemBody] = []
	for at in [Vector3(6, 6, 6), Vector3(6, 6, 6.65), Vector3(6, 6, -2), Vector3(6, 6, -1.35)]:
		var dv := box(at, 10.0, Vector3(0.5, 0.5, 0.5))
		dv.freeze = true
		var cb := ChemBody.new()
		cb.name = &"Chem"
		cb.city = c
		dv.add_child(cb)
		bodies.append(cb)
	await step(3)
	bodies[0].burning = 1.0
	bodies[2].add(&"frozen", 1.0)
	await wait(15.0)
	check(bodies[0].burning < 0.3 and bodies[1].burning < 0.3, "two burning bodies side by side burn out (%.2f, %.2f)" % [bodies[0].burning, bodies[1].burning])
	check(bodies[2].frozen < 0.8 and bodies[3].frozen < 0.8, "two frozen bodies side by side thaw (%.2f, %.2f)" % [bodies[2].frozen, bodies[3].frozen])
	for bd in bodies:
		bd.body.queue_free()
	var wets: Array[ChemBody] = []
	for x in [6.0, 6.75]:
		var wb := box(Vector3(x, 6, 2), 10.0, Vector3(0.5, 0.5, 0.5))
		wb.freeze = true
		var cb := ChemBody.new()
		cb.name = &"Chem"
		cb.city = c
		wb.add_child(cb)
		wets.append(cb)
	await step(3)
	for cb in wets:
		cb.wet = 1.0
	wets[0].add(&"charged", 1.0)
	await wait(4.0)
	var q0 := wets[0].charged
	var q1 := wets[1].charged
	check(q0 < 0.3 and q1 < 0.3, "two wet bodies let a charge go (%.2f, %.2f)" % [q0, q1])
	for cb in wets:
		cb.body.queue_free()

	print("cost")
	var crowd: Array[ChemBody] = []
	for i in 100:
		crowd.append(chem_box(Vector3(-7 + (i % 10) * 1.5, 2.5, -7 + (i / 10) * 1.5)))
	await wait(1.0)
	var total := 0
	for i in 60:
		await physics_frame
		total += ChemBody.last_usec
	check(total / 60.0 <= 1000.0, "100 bodies: %.2f ms a frame on their states" % (total / 60000.0))
