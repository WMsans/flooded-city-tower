# tests/run.sh device_states
# The four states every device shares: charged runs it whatever its switch says, hot runs it harder and wears it
# faster, frozen halves it and lets the rest out on thaw, wet leaks its charge into what is wet and touches it.
extends TestLib

var c: CityWorld


func device(n: StringName, at: Vector3, frozen := true) -> RigidBody3D:
	var part: RigidBody3D = DeviceTable.scene(n).instantiate()
	c.parts.add_child(part)
	part.global_position = at
	part.freeze = frozen
	return part


func _run() -> void:
	c = await city()

	print("every device")
	var x := -7.0
	for n: StringName in DeviceTable.NAMES:
		var part := device(n, Vector3(x, 6.0, -7), true)
		x += 1.0
		var d := DeviceTable.device(part)
		var st: DeviceStates = part.get_node(^"States")
		var chem: ChemBody = part.get_node(^"Chem")
		await step(2)
		d.active = false
		chem.add(&"charged", 1.0)
		await wait(0.15)
		check(d.active, "%s: charged, it runs with its switch off" % n)
		chem.charged = 0.0
		await wait(0.25)
		check(not d.active, "%s: and stops when the charge goes" % n)
		var prop: String = DeviceStates.OUTPUT.get(n, "")
		var base: float = d.get(prop) if prop else 0.0
		chem.add(&"frozen", 1.0)
		await wait(0.25)
		check(is_equal_approx(st.factor, 0.5) and (prop == "" or is_equal_approx(d.get(prop), base * 0.5)),
			"%s: frozen, it runs at half (%s %.2f)" % [n, prop, d.get(prop) if prop else 0.0])
		part.queue_free()

	print("hot, frozen, wet")
	var fan := device(&"fan", Vector3(-6, 6, 0))
	var fd := DeviceTable.device(fan)
	var fs: DeviceStates = fan.get_node(^"States")
	var fc: ChemBody = fan.get_node(^"Chem")
	var thrust := (fd as Fan).thrust
	fd.active = true
	fc.burning = 1.0
	var wear0 := fd.wear
	await wait(1.0)
	check(is_equal_approx((fd as Fan).thrust, thrust * 1.5), "hot, it runs half as strong again (%.1f)" % (fd as Fan).thrust)
	check(fd.wear - wear0 > 2.5, "and wears three times as fast (%.2f s in 1 s)" % (fd.wear - wear0))
	fc.burning = 0.0
	fc.add(&"frozen", 1.0)
	await wait(2.0)
	check(fs.stored > 0.8, "frozen, it stores half its running (%.2f)" % fs.stored)
	fc.frozen = 0.0
	await wait(0.15)
	check(fs.factor > 2.0, "and lets it out at once on thaw (x%.1f)" % fs.factor)
	fan.queue_free()
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = Vector3(2.6, 2.7, 0.7) # against its thin face
	var leaky := device(&"fan", Vector3(2.6, 2.6, 0))
	await step(3)
	var lc: ChemBody = leaky.get_node(^"Chem")
	lc.wet = 1.0
	lc.add(&"charged", 1.0)
	check(await until(1.5, func() -> bool: return k.mode == Climber.STUNNED), "a wet, charged device leaks its charge into a wet climber touching it")
	k.queue_free()
	leaky.queue_free()

	print("a steel wire")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 2.5, 5)), Vector3(4, 0.5, 0.5), Mat.STEEL, true)
	await settle(c.world)
	var wired := device(&"fan", Vector3(3.5, 3.6, 5), false)
	await wait(0.6)
	var wd := DeviceTable.device(wired)
	wd.active = false
	c.world.add_element_sphere(Vector3(-1, 2.5, 5), 0.6, {"charge": 1.0}, 1.5, 20.0)
	check(await until(1.5, func() -> bool: return wd.active), "a fan at the end of a charged steel beam runs with its switch off")
	wired.queue_free()

	print("the Core")
	var core: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	c.parts.add_child(core)
	core.global_position = Vector3(0, 2.6, -3)
	await wait(1.0)
	var core_at := core.global_position
	var ring: Array[RigidBody3D] = []
	var i := 0
	for n: StringName in DeviceTable.NAMES:
		var a := TAU * i / DeviceTable.NAMES.size()
		var p := device(n, core_at + Vector3(cos(a), 0.2, sin(a)) * 1.6, false)
		p.look_at(core_at)
		ring.append(p)
		i += 1
	await step(3)
	for p in ring:
		(p.get_node(^"Chem") as ChemBody).add(&"charged", 1.0)
	await wait(3.0)
	check(core.global_position.distance_to(core_at) < 0.01, "charging every device round the Core cannot move it (%.3f m)" % core.global_position.distance_to(core_at))
