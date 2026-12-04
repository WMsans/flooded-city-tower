# tests/run.sh borrow
# Each device borrows from the piece it is glued to, or that touches its mouth: one row per device, over every
# material and state.
extends TestLib

var c: CityWorld
var stage := 0


func device(n: StringName, at: Vector3, frozen := true, basis := Basis()) -> RigidBody3D:
	var part: RigidBody3D = DeviceTable.scene(n).instantiate()
	c.parts.add_child(part)
	part.global_transform = Transform3D(basis, at)
	part.freeze = frozen
	return part


## A loose piece of `material`, `half` in size, at `at`.
func piece(material: int, at: Vector3, half: Vector3) -> RigidBody3D:
	var spot := Vector3(-30 + stage * 4.0, 12.0, 30)
	stage += 1
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.25, 0.25, 0.25), material, true)
	await settle(c.world)
	var p := c.bridge.tear_box(Transform3D(Basis(), spot), half, 250)
	c.world.dig_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), 250, true)
	p.global_position = at
	return p


func pad(material: int, at: Vector3, half := Vector3(0.75, 0.5, 0.75)) -> void:
	c.world.build_box(Transform3D(Basis(), at), half, material, true)


func chem(at: Vector3) -> Dictionary:
	return c.world.get_chemistry(at)


func _run() -> void:
	c = await city()
	var east := Basis.looking_at(Vector3.LEFT) # its -Z west, so its +Z (a fan's front) east

	print("fan")
	for row: Array in [[-6.0, {"temperature": 600.0, "fire_strength": 1.0}], [0.0, {"temperature": -60.0}], [6.0, {"wetness": 1.0}]]:
		pad(Mat.TIMBER, Vector3(-5.6, 2.5, row[0]), Vector3(0.5, 0.5, 0.5))
		pad(Mat.TIMBER, Vector3(-1.5, 2.5, row[0]), Vector3(0.75, 0.5, 0.75))
	await settle(c.world)
	var fans: Array[RigidBody3D] = []
	for z in [-6.0, 0.0, 6.0]:
		var f := device(&"fan", Vector3(-4.8, 2.6, z), true, east)
		fans.append(f)
	c.world.add_element_sphere(Vector3(-5.6, 2.9, -6), 0.5, {"temperature": 600.0, "fire_strength": 1.0}, 0.3)
	c.world.add_element_sphere(Vector3(-5.6, 2.9, 0), 0.7, {"temperature": -60.0}, 30.0, 8.0)
	c.world.add_element_sphere(Vector3(-5.6, 2.9, 6), 0.7, {"wetness": 1.0}, 30.0, 8.0)
	await wait(1.0)
	for f in fans:
		DeviceTable.device(f).active = true
	check(await until(5.0, func() -> bool: return chem(Vector3(-1.5, 2.9, -6)).burning), "a fan blows the fire at its back out of its front")
	check(await until(5.0, func() -> bool: return chem(Vector3(-1.5, 2.9, 0)).temperature < -5.0), "and the frost (%.0f)" % chem(Vector3(-1.5, 2.9, 0)).temperature)
	check(await until(5.0, func() -> bool: return chem(Vector3(-1.5, 2.9, 6)).wetness > 0.5), "and the wet")
	for f in fans:
		f.queue_free()

	print("cannon")
	var breech := await piece(Mat.STEEL, Vector3(4, 2.6, -6), Vector3(0.75, 0.5, 0.75))
	await rest([breech])
	var cannon := device(&"cannon", breech.global_position + Vector3(0, 0.5 + 0.3, 0), false, Basis.looking_at(Vector3.LEFT))
	await step(2)
	check(c.bonds.bond(cannon, breech), "a cannon glues to a steel block")
	c.world.add_element_sphere(breech.global_position, 1.2, {"wetness": 1.0}, 2.0, 8.0)
	await wait(1.0)
	var vol0 := (c.bridge.fragment_of(breech) as VoxelFragment).get_volume()
	var shots: Array = []
	(DeviceTable.device(cannon) as Cannon).fired.connect(func(_b: RigidBody3D) -> void: shots.append(Engine.get_physics_frames()))
	(DeviceTable.device(cannon) as Cannon).fire()
	await wait(0.5)
	var ball: RigidBody3D = null
	for p in c.parts.get_children():
		if p.has_meta(&"tk_projectile") and c.bridge.fragment_of(p):
			ball = p
	check(ball != null and (c.bridge.fragment_of(ball) as VoxelFragment).get_materials().has(Mat.STEEL), "it fires a ball of steel cut from the block")
	check(ball != null and (c.bridge.fragment_of(ball) as VoxelFragment).get_wetness() > 0.3, "wet, as the block is")
	check((c.bridge.fragment_of(breech) as VoxelFragment).get_volume() < vol0 - 0.05, "and the block has a hole (%.2f of %.2f m3)" % [(c.bridge.fragment_of(breech) as VoxelFragment).get_volume(), vol0])
	cannon.queue_free()
	breech.queue_free()

	print("time bomb")
	var slab := await piece(Mat.TIMBER, Vector3(4, 2.6, 0), Vector3(1.0, 0.25, 1.0))
	await rest([slab])
	var bomb := device(&"time_bomb", slab.global_position + Vector3(0, 0.25 + 0.35, 0), false)
	await step(2)
	check(c.bonds.bond(bomb, slab), "a time bomb glues to a timber slab")
	var slab_y := slab.global_position.y
	(DeviceTable.device(bomb) as TimeBomb).explode()
	var flew := {}
	for i in 40:
		await physics_frame
		for p in c.parts.get_children():
			var f: VoxelFragment = c.bridge.fragment_of(p as RigidBody3D) if p is RigidBody3D else null
			if f and f.get_materials().has(Mat.TIMBER) and (p as Node3D).global_position.y > slab_y + 0.5:
				flew[p] = true
	for p in c.parts.get_children():
		var f: VoxelFragment = c.bridge.fragment_of(p as RigidBody3D) if p is RigidBody3D else null
		if f: print("  piece %s y %.2f vol %.2f mats %s" % [p.name, (p as Node3D).global_position.y, f.get_volume(), f.get_materials()])
	check(flew.size() >= 2, "its blast throws pieces of the slab (%d)" % flew.size())

	print("spring")
	var heights := {}
	for m in [Mat.RUBBER, Mat.STEEL, Mat.GLASS]:
		var at := Vector3(-6 + heights.size() * 4.0, 2.5, 4)
		pad(m, at, Vector3(0.75, 0.5, 0.75))
		await settle(c.world)
		var sp := device(&"spring", at + Vector3(0, 0.5 + 0.25, 0), true)
		DeviceTable.device(sp).active = true
		await wait(0.3)
		var load := box(at + Vector3(0, 1.6, 0), 40.0, Vector3(0.4, 0.4, 0.4))
		var top := 0.0
		for i in 90:
			await physics_frame
			top = maxf(top, load.global_position.y)
		heights[m] = top - at.y
		if m == Mat.GLASS:
			check(c.world.raycast(at + Vector3(0, 0.4, 0), Vector3.DOWN, 1.0).get("material", -1) != Mat.GLASS, "glass springs once, and shatters")
		sp.queue_free()
		load.queue_free()
	check(heights[Mat.RUBBER] >= 1.5 * heights[Mat.STEEL], "a spring on rubber throws further than on steel (%.1f m against %.1f)" % [heights[Mat.RUBBER], heights[Mat.STEEL]])

	print("balloon")
	pad(Mat.STEEL, Vector3(5, 2.25, 6), Vector3(1, 0.25, 1))
	pad(Mat.STEEL, Vector3(1, 2.25, 6), Vector3(1, 0.25, 1))
	await settle(c.world)
	c.world.add_element_sphere(Vector3(5, 2.3, 6), 1.2, {"temperature": 300.0}, 30.0, 8.0)
	c.world.add_element_sphere(Vector3(1, 2.3, 6), 1.2, {"temperature": -60.0}, 30.0, 8.0)
	await wait(1.0)
	var warm := device(&"balloon", Vector3(5, 2.8, 6), false)
	var cold := device(&"balloon", Vector3(1, 5.0, 6), false)
	DeviceTable.device(cold).active = true
	var warm_y := warm.global_position.y
	var warm_top := warm_y
	for i in 300:
		await physics_frame
		warm_top = maxf(warm_top, warm.global_position.y)
	check(warm_top > warm_y + 1.0, "a balloon rises off a hot steel plate (%.1f m)" % (warm_top - warm_y))
	check(cold.global_position.y < 4.0, "a lit balloon sinks over frost (%.1f)" % cold.global_position.y)
	warm.queue_free()
	cold.queue_free()

	print("rocket")
	var fuel := await piece(Mat.FUEL, Vector3(-4, 2.6, -2), Vector3(0.5, 0.5, 0.5))
	var brick := await piece(Mat.STEEL, Vector3(-1, 2.6, -2), Vector3(0.5, 0.5, 0.5))
	await rest([fuel, brick])
	var rockets: Array[RigidBody3D] = []
	for p in [fuel, brick]:
		var r := device(&"rocket", p.global_position + Vector3(0, 0.5 + 0.25, 0), false)
		await step(2)
		check(c.bonds.bond(r, p), "a rocket glues")
		rockets.append(r)
	await wait(0.4)
	check(DeviceTable.device(rockets[0]).durability > 1.5 * DeviceTable.device(rockets[1]).durability, "glued to fuel it burns longer (%.0f s against %.0f)" % [DeviceTable.device(rockets[0]).durability, DeviceTable.device(rockets[1]).durability])
	for r in rockets + [fuel, brick]:
		r.queue_free()
	pad(Mat.TIMBER, Vector3(7, 2.5, -2), Vector3(0.5, 0.5, 0.5))
	await settle(c.world)
	var lit := device(&"rocket", Vector3(7, 2.6, -3.2), true, Basis.looking_at(Vector3.FORWARD)) # its back, +Z, toward the pad
	DeviceTable.device(lit).active = true
	check(await until(4.0, func() -> bool: return chem(Vector3(7, 2.9, -2)).burning), "its exhaust lights what is behind it")
	lit.queue_free()

	print("wheel")
	pad(Mat.TIMBER, Vector3(-4, 2.5, -7), Vector3(1.5, 0.5, 0.75))
	await settle(c.world)
	var rims := {}
	for m in [Mat.STEEL, Mat.ICE]:
		var hub := await piece(m, Vector3(-4 + rims.size() * 8.0, 3.6, -7.6), Vector3(0.5, 0.5, 0.25))
		hub.freeze = true
		var w := device(&"wheel", hub.global_position + Vector3(0, -0.1, 0.25 + 0.15), true)
		await step(2)
		check(c.bonds.bond(w, hub), "a wheel glues")
		hub.freeze = false
		w.freeze = false
		DeviceTable.device(w).active = true
		rims[m] = w
	await wait(0.5)
	check((DeviceTable.device(rims[Mat.ICE]) as Wheel).friction < 0.2, "a wheel on ice slips (friction %.2f)" % (DeviceTable.device(rims[Mat.ICE]) as Wheel).friction)
	check(await until(4.0, func() -> bool: return chem(Vector3(rims[Mat.STEEL].global_position.x, 2.95, rims[Mat.STEEL].global_position.z)).temperature > 100.0), "a steel wheel throws sparks off the timber")

	print("emitters")
	var beam := await piece(Mat.STEEL, Vector3(2, 5.0, -4), Vector3(1.5, 0.25, 0.25))
	beam.freeze = true # off the warm ground, which steel would draw its heat from
	var ch := device(&"chiller", beam.global_position + Vector3(1.5 + 0.4, 0, 0), true, Basis.looking_at(Vector3.LEFT))
	DeviceTable.device(ch).active = true
	var far := beam.global_position + Vector3(-1.3, 0, 0)
	check(await until(3.0, func() -> bool: return (c.bridge.fragment_of(beam) as VoxelFragment).get_chemistry(far).get("frost", 0.0) > 0.5), "a chiller pressed to a steel beam frosts the whole of it")
	ch.queue_free()
	beam.queue_free()

	print("trigger")
	var kinds := ["wet", "frozen", "charged", "burning", "loaded"]
	var trig := {}
	var fired := {}
	for i in kinds.size():
		var base := await piece(Mat.STEEL if kinds[i] == "charged" else Mat.TIMBER, Vector3(-6 + i * 3.0, 2.6, 1.5), Vector3(0.75, 0.25, 0.75))
		await rest([base])
		var t := device(&"trigger", base.global_position + Vector3(0.4, 0.25 + 0.125, 0.4), false)
		await step(2)
		c.bonds.bond(t, base)
		var td := DeviceTable.device(t) as TkTrigger
		td.active = true
		td.min_mass = 1e9 # nothing presses the plate itself
		fired[kinds[i]] = 0
		td.triggered.connect(func(_b: Node3D) -> void: fired[kinds[i]] += 1)
		trig[kinds[i]] = base
	await wait(0.5)
	c.world.add_element_sphere(trig["wet"].global_position, 1.2, {"wetness": 1.0}, 1.0, 8.0)
	c.world.add_element_sphere(trig["frozen"].global_position, 1.2, {"temperature": -60.0}, 2.0, 8.0)
	c.world.add_element_sphere(trig["charged"].global_position, 1.2, {"charge": 1.0}, 1.0, 20.0)
	c.world.add_element_sphere(trig["burning"].global_position + Vector3(-0.4, 0.2, -0.4), 0.5, {"temperature": 600.0, "fire_strength": 1.0}, 0.3)
	box(trig["loaded"].global_position + Vector3(-0.3, 0.8, -0.3), 30.0, Vector3(0.3, 0.3, 0.3))
	await wait(3.0)
	for k: String in kinds:
		check(fired[k] >= 1, "a trigger fires on its piece becoming %s" % k)

	print("hover plate")
	var plate := await piece(Mat.STEEL, Vector3(6, 6.0, 3), Vector3(0.5, 0.25, 0.5))
	plate.freeze = true
	var hover := device(&"hover_plate", plate.global_position + Vector3(0, 0.25 + 0.2, 0), true)
	await step(2)
	check(c.bonds.bond(hover, plate), "a hover plate glues to steel")
	c.world.add_element_sphere(plate.global_position, 1.0, {"charge": 1.0}, 2.5, 20.0)
	await wait(0.3)
	plate.freeze = false
	hover.freeze = false
	c.bonds.body_of(plate).freeze = false # the welded island was made while they were frozen
	await wait(1.5)
	check(plate.global_position.y > 4.0, "it holds while the steel is charged (at %.1f m; the floor is at 2)" % plate.global_position.y)
	check(await until(4.0, func() -> bool: return plate.global_position.y < 3.0), "and lets go when the charge is gone")

	print("stabilizer")
	var deck := await piece(Mat.TIMBER, Vector3(-2, 6.0, 7), Vector3(0.75, 0.25, 0.75))
	deck.freeze = true
	var stab := device(&"stabilizer", deck.global_position + Vector3(0, 0.25 + 0.3, 0), true)
	await step(2)
	check(c.bonds.bond(stab, deck), "a stabilizer glues")
	var sd := DeviceTable.device(stab)
	sd.active = true
	(stab.get_node(^"Chem") as ChemBody).add(&"frozen", 1.0)
	(stab.get_node(^"Chem") as ChemBody).add(&"frozen", 1.0)
	deck.freeze = false
	stab.freeze = false
	c.bonds.body_of(deck).freeze = false
	await wait(0.3)
	var isl := c.bonds.body_of(deck)
	var b0 := isl.global_basis
	isl.apply_torque_impulse(Vector3(1, 0, 0) * isl.mass * 3.0)
	await wait(0.5)
	check(rad_to_deg(b0.y.angle_to(isl.global_basis.y)) < 1.0, "frozen, it locks its build's angle (%.1f°)" % rad_to_deg(b0.y.angle_to(isl.global_basis.y)))

	print("stick")
	var seat := await piece(Mat.TIMBER, Vector3(2, 6.0, 7), Vector3(1.0, 0.25, 0.75))
	seat.freeze = true
	var stick := device(&"steering_stick", seat.global_position + Vector3(-0.6, 0.25 + 0.45, 0), true)
	var spring := device(&"spring", seat.global_position + Vector3(0.5, 0.25 + 0.25, 0), true)
	await step(2)
	c.bonds.bond(stick, seat)
	c.bonds.bond(spring, seat)
	var sb := stick.get_node(^"Borrow")
	sb.pulse()
	await step(2)
	check(DeviceTable.device(spring).active, "the stick's button pulses every device in its build")
	await wait(0.5)
	check(not DeviceTable.device(spring).active, "for a moment")

	print("a piece gone mid-use")
	var gone := await piece(Mat.TIMBER, Vector3(-6, 2.6, 7), Vector3(0.5, 0.5, 0.5))
	await rest([gone])
	var gf := device(&"fan", gone.global_position + Vector3(0, 0.5 + 0.3, 0), false)
	await step(2)
	c.bonds.bond(gf, gone)
	DeviceTable.device(gf).active = true
	await wait(0.3)
	gone.queue_free()
	await wait(0.5)
	check(is_instance_valid(gf) and (gf.get_node(^"Borrow") as Borrow).source().get("part") == null, "the glued piece gone, the fan runs on with no source and no error")
