# tests/run.sh nozzles
# Nozzles (stream, wide_coat, mortar, jet), recoil on shooter and stood-on fragment, and the close blast.
extends TestLib

var c: CityWorld


func _climber_at(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	_root.add_child(k)
	k.global_position = at
	return k


func _run() -> void:
	print("Nozzles definitions and cycle_nozzle")
	check(Nozzles.ALL == [&"stream", &"wide_coat", &"mortar", &"jet"], "Nozzles.ALL matches four nozzles")
	var expected := {
		&"stream": {"cost": 1, "cooldown": 0.08, "speed": 26.0, "gravity": 14.0, "radius": 0.5, "recoil": 0.6, "delivery": &"shot"},
		&"wide_coat": {"cost": 1, "cooldown": 0.12, "radius": 1.5, "recoil": 0.2, "delivery": &"cone"},
		&"mortar": {"cost": 4, "cooldown": 0.6, "speed": 14.0, "gravity": 18.0, "radius": 1.1, "recoil": 1.5, "delivery": &"glob"},
		&"jet": {"cost": 1, "cooldown": 0.03, "speed": 45.0, "gravity": 4.0, "radius": 0.35, "recoil": 2.2, "delivery": &"beam"},
	}
	for n: StringName in Nozzles.ALL:
		var d := Nozzles.def(n)
		var exp: Dictionary = expected[n]
		var ok := true
		for k: String in exp:
			if not d.has(k):
				ok = false
			elif exp[k] is float:
				ok = ok and is_equal_approx(float(d[k]), float(exp[k]))
			else:
				ok = ok and d[k] == exp[k]
		check(ok, "Nozzles.def(&\"%s\") matches starting values" % n)

	c = await city()

	c.world.build_box(Transform3D(Basis(), Vector3(-4.0, 3.5, -5.0)), Vector3(1.5, 1.5, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(4.0, 4.0, -5.0)), Vector3(2.5, 2.0, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, 5.0)), Vector3(1.5, 2.0, 1.0), Mat.CONCRETE, true)
	await settle(c.world)

	var p := player(c, Vector3(-4.0, 2.1, -1.8))
	await step(4)

	print("cycle_nozzle only cycles through nozzles held")
	p.sprayer.cycle_nozzle()
	check(p.sprayer.nozzle == &"stream", "cycle_nozzle stays on stream when only stream is held")
	p.sprayer.add_nozzle(&"mortar")
	p.sprayer.add_nozzle(&"mortar")
	check(p.sprayer.nozzles == [&"stream", &"mortar"], "add_nozzle unlocks without duplicates")
	p.sprayer.cycle_nozzle()
	check(p.sprayer.nozzle == &"mortar", "cycle_nozzle advances to mortar")
	p.sprayer.cycle_nozzle()
	check(p.sprayer.nozzle == &"stream", "cycle_nozzle wraps to stream without visiting unheld nozzles")
	p.sprayer.add_nozzle(&"wide_coat")
	p.sprayer.add_nozzle(&"jet")
	check(p.sprayer.nozzles.size() == 4, "all four nozzles can be held")

	print("each nozzle consumes cost units per shot")
	var ch := p.sprayer.chambers[0]
	ch.fill(Mat.STEEL, {}, 20) # dense carrier so skyward shots do not spawn a raft on open water mid-test
	p.look_at_point(p.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	var costs := {&"stream": 1, &"wide_coat": 1, &"mortar": 4, &"jet": 1}
	for n: StringName in Nozzles.ALL:
		while p.sprayer.nozzle != n:
			p.sprayer.cycle_nozzle()
		var before := ch.amount
		check(p.sprayer.spray_once(), "%s fires a shot" % n)
		check(before - ch.amount == int(costs[n]), "%s consumes %d unit(s) (%d -> %d)" % [n, int(costs[n]), before, ch.amount])

	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 3)
	while p.sprayer.nozzle != &"mortar":
		p.sprayer.cycle_nozzle()
	check(not p.sprayer.spray_once() and ch.amount == 3, "mortar refuses when chamber holds < 4 units")

	print("wide_coat repaints concrete wall to glass without changing density")
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.GLASS, {}, Nozzles.WIDE_COAT_PULSE)
	while p.sprayer.nozzle != &"wide_coat":
		p.sprayer.cycle_nozzle()
	p.global_position = Vector3(-4.0, 2.1, -1.8)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(Vector3(-4.0, 3.2, -4.0))
	await step(2)
	var wall_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 3.0)
	check(not wall_hit.is_empty() and int(wall_hit.material) == Mat.CONCRETE, "concrete wall within wide_coat 3 m range")
	var dens_surf0 := c.world.get_density(wall_hit.position)
	var dens_in0 := c.world.get_density(wall_hit.position - wall_hit.normal * 0.2)
	check(p.sprayer.spray_once(), "wide_coat fired at concrete wall")
	await settle(c.world)
	check(is_equal_approx(c.world.get_density(wall_hit.position), dens_surf0), "wide_coat leaves surface density unchanged")
	check(is_equal_approx(c.world.get_density(wall_hit.position - wall_hit.normal * 0.2), dens_in0), "wide_coat leaves interior density unchanged")
	var after_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 3.0)
	check(not after_hit.is_empty() and int(after_hit.material) == Mat.GLASS, "wide_coat raycast reads Mat.GLASS")
	c.world.expose_inner_material = false
	var surf_frag := c.world.tear_box(Transform3D(Basis(), wall_hit.position - wall_hit.normal * 0.1), Vector3(0.7, 0.7, 0.2), 250)
	check(surf_frag != null and surf_frag.get_materials().has(Mat.GLASS), "wide_coat surface layer is Mat.GLASS")
	var deep_mat := inside_material(c.world, wall_hit.position - wall_hit.normal * 1.1)
	c.world.expose_inner_material = true
	check(deep_mat == Mat.CONCRETE, "wide_coat leaves 1 m deep Mat.CONCRETE intact (%d)" % deep_mat)

	print("wide_coat on bodies: state only (no hurt) and fragment veneer")
	var frag_body: RigidBody3D = c.bodies.spawn(Vector3(0.0, 8.0, 0.0), 0.7, Mat.CONCRETE)
	frag_body.freeze = true
	frag_body.global_position = Vector3(0.0, 3.3, -1.8)
	var frag: VoxelFragment = c.bodies.fragment_of(frag_body)
	var frag_vol0 := frag.get_volume()
	p.global_position = Vector3(0.0, 2.1, 0.2)
	await step(2)
	p.look_at_point(frag_body.global_position)
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.GLASS, {}, Nozzles.WIDE_COAT_PULSE)
	check(p.sprayer.spray_once(), "wide_coat fired at concrete fragment")
	await settle(c.world)
	check(is_equal_approx(frag.get_volume(), frag_vol0), "wide_coat on fragment keeps volume unchanged")
	var f_hit := frag.get_material(frag_body.global_position + Vector3(0.0, 0.0, 0.5))
	check(f_hit == Mat.GLASS, "wide_coat repainted fragment surface to Mat.GLASS (%d)" % f_hit)
	frag_body.queue_free()

	var target_k := _climber_at(Vector3(0.0, 2.7, -1.5))
	target_k.idle = true
	await step(6)
	p.global_position = Vector3(0.0, 2.1, 0.2)
	await step(2)
	p.look_at_point(target_k.global_position)
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.STEEL, {"oil": 1.0}, Nozzles.WIDE_COAT_PULSE)
	check(p.sprayer.spray_once(), "wide_coat steel+oil fired at climber")
	await step(4)
	check(is_equal_approx(target_k.health, Climber.HEALTH), "wide_coat on climber deals no kinetic damage (hp=%.1f)" % target_k.health)
	check(target_k.chem.oiled > 0.3, "wide_coat transfers carried state onto climber (oiled=%.2f)" % target_k.chem.oiled)
	target_k.queue_free()

	print("mortar builds a sphere of radius ~ 1.1 and refunds full cost")
	p.global_position = Vector3(4.0, 2.1, -1.8)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(Vector3(4.0, 3.8, -4.0))
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 12)
	while p.sprayer.nozzle != &"mortar":
		p.sprayer.cycle_nozzle()
	var edit_aabbs: Array[AABB] = []
	var conn := func(aabb: AABB, _r: Dictionary) -> void:
		edit_aabbs.append(aabb)
	c.world.terrain_edited.connect(conn)
	check(p.sprayer.spray_once(), "mortar shot fired at wall")
	await wait(0.5)
	await settle(c.world)
	c.world.terrain_edited.disconnect(conn)
	check(edit_aabbs.size() == 1, "mortar triggered 1 terrain build edit (%d)" % edit_aabbs.size())
	if edit_aabbs.size() == 1:
		var eb := edit_aabbs[0]
		var sphere_c := eb.get_center()
		check(is_equal_approx(eb.size.x, 2.2) and is_equal_approx(eb.size.y, 2.2) and is_equal_approx(eb.size.z, 2.2),
			"mortar edit diameter is ~ 2.2 m (radius 1.1): %s" % eb.size)
		check(c.world.get_density(sphere_c + Vector3(0.0, 0.0, 0.85)) > 0.2, "mortar solid at +0.85 m outward")
		check(c.world.get_density(sphere_c + Vector3(0.85, 0.0, 0.3)) > 0.2, "mortar solid at +0.85 m X")
		check(c.world.get_density(sphere_c + Vector3(-0.85, 0.0, 0.3)) > 0.2, "mortar solid at -0.85 m X")
		check(c.world.get_density(sphere_c + Vector3(0.0, 0.85, 0.3)) > 0.2, "mortar solid at +0.85 m Y")
		check(c.world.get_density(sphere_c + Vector3(0.0, 0.0, 1.8)) < 0.1, "mortar air beyond 1.8 m outward")
		check(c.world.get_density(sphere_c + Vector3(1.5, 0.0, 0.5)) < 0.1, "mortar air beyond 1.5 m sideways")
		check(inside_material(c.world, sphere_c + Vector3(0.0, 0.0, 0.45)) == Mat.FOAM, "mortar built Mat.FOAM")

	# Self-guard refunds mortar's full cost (4).
	p.global_position = Vector3(0.0, 2.1, 1.0)
	await step(2)
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	var before_sg := ch.amount
	p.sprayer.spray_once()
	await wait(0.3)
	check(ch.amount == before_sg, "mortar self-guard refunds full 4 units (%d == %d)" % [ch.amount, before_sg])

	print("jet with water pushes swimming player >= 3x farther in 1 s than stream with water")
	c.flood.level = 4.0
	var sw := player(c, Vector3(-12.0, 2.4, 0.0))
	sw.sprayer.add_nozzle(&"jet")
	sw.rotation.y = PI * 0.5
	sw.camera.rotation.x = 0.0
	await step(6)
	check(sw.state == Player.SWIM, "player is swimming before recoil test")

	sw.sprayer.chambers[0].fill(Mat.WATER, {}, Chamber.CAPACITY)
	while sw.sprayer.nozzle != &"stream":
		sw.sprayer.cycle_nozzle()
	var x_stream0 := sw.global_position.x
	sw.intent = {"move": Vector2.ZERO, "spray": true}
	await step(60)
	sw.intent = {"move": Vector2.ZERO, "spray": false}
	var dist_stream := sw.global_position.x - x_stream0

	sw.global_position = Vector3(-12.0, 2.4, 0.0)
	sw.velocity = Vector3.ZERO
	sw.rotation.y = PI * 0.5
	sw.camera.rotation.x = 0.0
	await step(6)
	sw.sprayer.chambers[0].fill(Mat.WATER, {}, Chamber.CAPACITY)
	while sw.sprayer.nozzle != &"jet":
		sw.sprayer.cycle_nozzle()
	var x_jet0 := sw.global_position.x
	sw.intent = {"move": Vector2.ZERO, "spray": true}
	await step(60)
	sw.intent = {"move": Vector2.ZERO, "spray": false}
	var dist_jet := sw.global_position.x - x_jet0
	check(dist_stream > 0.0 and dist_jet >= dist_stream * 3.0,
		"jet pushes swimming player >= 3x farther in 1 s than stream (jet=%.2f m, stream=%.2f m)" % [dist_jet, dist_stream])

	# Non-water carrier recoil is 0.5x water recoil.
	sw.global_position = Vector3(-12.0, 2.4, 0.0)
	sw.velocity = Vector3.ZERO
	sw.rotation.y = PI * 0.5
	sw.camera.rotation.x = 0.0
	await step(6)
	sw.sprayer.chambers[0].take(Chamber.CAPACITY)
	sw.sprayer.chambers[0].fill(Mat.WATER, {}, 5)
	sw.sprayer.spray_once()
	var vx_water := sw.velocity.x
	sw.velocity = Vector3.ZERO
	sw.sprayer.chambers[0].take(Chamber.CAPACITY)
	sw.sprayer.chambers[0].fill(Mat.FOAM, {}, 5)
	sw.sprayer.spray_once()
	var vx_foam := sw.velocity.x
	check(is_equal_approx(vx_foam, vx_water * 0.5),
		"non-water recoil is 0.5x water recoil (%.2f vs %.2f)" % [vx_foam, vx_water])
	sw.queue_free()

	print("recoil transfers impulse to stood-on fragment body")
	c.flood.level = 0.0
	var raft_spot := Vector3(4.0, 3.25, 4.0)
	c.world.build_box(Transform3D(Basis(), raft_spot), Vector3(1.5, 0.75, 1.5), Mat.FOAM, true)
	await settle(c.world)
	var raft := c.bodies.tear_box(Transform3D(Basis(), raft_spot), Vector3(1.0, 0.25, 1.0), 250)
	c.world.dig_box(Transform3D(Basis(), raft_spot), Vector3(1.6, 0.85, 1.6), 250, true)
	await settle(c.world)
	raft.global_position = Vector3(16.0, 0.8, 0.0)
	await wait(1.0)
	var sailor := player(c, raft.global_position + Vector3(0.0, 0.6, 0.0))
	sailor.sprayer.add_nozzle(&"jet")
	while sailor.sprayer.nozzle != &"jet":
		sailor.sprayer.cycle_nozzle()
	sailor.rotation.y = PI * 0.5
	sailor.camera.rotation.x = 0.0
	await until(1.5, func() -> bool: return sailor.floor_collider() == raft)
	check(sailor.floor_collider() == raft, "sailor stands on fragment body")
	var raft_x0 := raft.global_position.x
	sailor.sprayer.chambers[0].fill(Mat.WATER, {}, Chamber.CAPACITY)
	sailor.intent = {"move": Vector2.ZERO, "spray": true}
	await step(20)
	sailor.intent = {"move": Vector2.ZERO, "spray": false}
	check(raft.global_position.x - raft_x0 > 0.3,
		"recoil pushes stood-on fragment body opposite aim (dx=%.2f m)" % (raft.global_position.x - raft_x0))
	sailor.queue_free()
	raft.queue_free()

	print("close blast knocks clinging climber to LOOSE and shoves loose bodies")
	var bait := player(c, Vector3(-5.0, 6.5, 5.0))
	bait.active = false
	var cl := _climber_at(Vector3(-5.0, 2.7, 3.5))
	check(await until(4.0, func() -> bool: return cl.mode == Climber.CRAWL and cl.global_position.y > 3.0),
		"climber clinging on concrete wall (y=%.2f)" % cl.global_position.y)
	p.global_position = Vector3(-5.0, 2.1, 2.9)
	await step(2)
	p.look_at_point(cl.global_position)
	await step(2)
	while p.sprayer.nozzle != &"mortar":
		p.sprayer.cycle_nozzle()
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.STEEL, {}, 5)
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await step(3)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	await step(2)
	check(cl.mode == Climber.LOOSE, "close-blast tap knocks clinging climber to Climber.LOOSE (mode=%d)" % cl.mode)
	check(is_equal_approx(cl.health, Climber.HEALTH), "close-blast does not deal steel slug damage (hp=%.1f)" % cl.health)
	check(ch.amount == 4, "close-blast costs 1 unit regardless of nozzle (amt=%d)" % ch.amount)
	cl.queue_free()
	bait.queue_free()

	var crate := box(Vector3(0.0, 2.6, -1.2), 10.0, Vector3(0.8, 0.8, 0.8))
	await step(4)
	p.global_position = Vector3(0.0, 2.1, 0.0)
	await step(2)
	p.look_at_point(crate.global_position)
	await step(2)
	var crate_z0 := crate.global_position.z
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await step(3)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	await step(10)
	check(crate.global_position.z < crate_z0 - 0.5,
		"close-blast shoves loose body away (dz=%.2f)" % (crate.global_position.z - crate_z0))
	crate.queue_free()

	# A press >= TAP (0.15 s) triggers normal spray rather than close blast.
	var crate2 := box(Vector3(0.0, 3.6, -1.7), 10.0, Vector3(0.8, 0.8, 0.8))
	crate2.gravity_scale = 0.0
	await step(4)
	p.global_position = Vector3(0.0, 2.1, 0.0)
	await step(2)
	p.look_at_point(crate2.global_position)
	await step(2)
	while p.sprayer.nozzle != &"mortar":
		p.sprayer.cycle_nozzle()
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 8)
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await step(12)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	await step(2)
	check(ch.amount == 4, "hold >= TAP fires normal mortar (cost 4 -> amt=%d)" % ch.amount)
	crate2.queue_free()

	print("wide_coat is priced by what it paints, and siphoning it back gives no more")
	p.global_position = Vector3(-5.0, 2.1, 2.4) # facing the concrete wall the climber was on, 1.6 m off
	p.velocity = Vector3.ZERO
	while p.sprayer.nozzle != &"wide_coat":
		p.sprayer.cycle_nozzle()
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, Nozzles.WIDE_COAT_PULSE - 1)
	p.look_at_point(Vector3(-5.0, 3.5, 4.0))
	await step(2)
	check(not p.sprayer.spray_once() and ch.amount == Nozzles.WIDE_COAT_PULSE - 1, "it needs a full pulse in the chamber to fire")
	ch.fill(Mat.FOAM, {}, Chamber.CAPACITY)
	var spent := 0
	var each: Array[int] = []
	for aim: Vector3 in [Vector3(-5.5, 3.0, 4.0), Vector3(-4.5, 3.0, 4.0), Vector3(-5.0, 4.0, 4.0), Vector3(-5.0, 5.0, 4.0)]:
		p.look_at_point(aim)
		await step(2)
		var before := ch.amount
		p.sprayer.spray_once()
		each.append(before - ch.amount)
		spent += before - ch.amount
	await settle(c.world)
	check(each.max() > 1 and each.max() < Nozzles.WIDE_COAT_PULSE, "a pulse on a wall costs what it paints, under a full pulse (%s)" % [each])
	ch.take(Chamber.CAPACITY)
	var got := 0
	for i in 4:
		for x in range(-13, -6):
			for y in range(4, 12):
				p.look_at_point(Vector3(x * 0.5, y * 0.5, 4.0))
				await physics_frame
				got += p.sprayer.siphon_once()
	check(got > 0 and got <= spent, "siphoned back: %d units of the %d spent" % [got, spent])
	p.queue_free()
