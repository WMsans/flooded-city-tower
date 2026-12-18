# tests/run.sh nozzles
# The Stream and the old nozzles as relics (wide_coat, mortar, jet): what each costs and does, recoil on shooter and
# stood-on fragment, and the close blast.
extends TestLib

var c: CityWorld


func _climber_at(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	_root.add_child(k)
	k.global_position = at
	return k


## `p` holds just the relic `n` (the Stream, with none, for &"stream").
func _nozzle(p: Player, n: StringName) -> void:
	p.sprayer.relics.reset()
	if n != &"stream":
		p.sprayer.relics.add(n)


func _run() -> void:
	print("the relic nozzles")
	for id: StringName in [&"wide_coat", &"mortar", &"jet"]:
		check(Relics.ids().has(id), "%s is a relic" % id)

	c = await city()

	c.world.build_box(Transform3D(Basis(), Vector3(-4.0, 3.5, -5.0)), Vector3(1.5, 1.5, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(4.0, 4.0, -5.0)), Vector3(2.5, 2.0, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, 5.0)), Vector3(1.5, 2.0, 1.0), Mat.CONCRETE, true)
	await settle(c.world)

	var p := player(c, Vector3(-4.0, 2.1, -1.8))
	await step(4)

	print("each nozzle consumes cost units per shot")
	var ch := p.sprayer.tank
	ch.fill(Mat.STEEL, {}, 20) # dense carrier so skyward shots do not spawn a raft on open water mid-test
	p.look_at_point(p.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	var costs := {&"stream": 1, &"wide_coat": 1, &"mortar": 4, &"jet": 1}
	for n: StringName in [&"stream", &"wide_coat", &"mortar", &"jet"]:
		_nozzle(p, n)
		var before := ch.total()
		check(p.sprayer.spray_once(), "%s fires a shot" % n)
		check(before - ch.total() == int(costs[n]), "%s consumes %d unit(s) (%d -> %d)" % [n, int(costs[n]), before, ch.total()])

	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 3)
	_nozzle(p, &"mortar")
	check(p.sprayer.spray_once() and ch.empty(), "mortar fires with fewer than 4 units, and takes what is left")

	print("wide_coat repaints concrete wall to glass without changing density")
	ch.held.clear()
	ch.fill(Mat.GLASS, {}, Nozzles.WIDE_COAT_PULSE)
	_nozzle(p, &"wide_coat")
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
	ch.held.clear()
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
	ch.held.clear()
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
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 12)
	_nozzle(p, &"mortar")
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
	var before_sg := ch.total()
	p.sprayer.spray_once()
	await wait(0.3)
	check(ch.total() == before_sg, "mortar self-guard refunds full 4 units (%d == %d)" % [ch.total(), before_sg])

	print("jet with water pushes swimming player >= 3x farther in 1 s than stream with water")
	c.flood.level = 4.0
	var sw := player(c, Vector3(-12.0, 2.4, 0.0))
	sw.rotation.y = PI * 0.5
	sw.camera.rotation.x = 0.0
	await step(6)
	check(sw.state == Player.SWIM, "player is swimming before recoil test")

	sw.sprayer.tank.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
	_nozzle(sw, &"stream")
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
	sw.sprayer.tank.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
	_nozzle(sw, &"jet")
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
	sw.sprayer.tank.held.clear()
	sw.sprayer.tank.fill(Mat.WATER, {}, 5)
	sw.sprayer.spray_once()
	var vx_water := sw.velocity.x
	sw.velocity = Vector3.ZERO
	sw.sprayer.tank.held.clear()
	sw.sprayer.tank.fill(Mat.FOAM, {}, 5)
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
	_nozzle(sailor, &"jet")
	sailor.rotation.y = PI * 0.5
	sailor.camera.rotation.x = 0.0
	await until(1.5, func() -> bool: return sailor.floor_collider() == raft)
	check(sailor.floor_collider() == raft, "sailor stands on fragment body")
	var raft_x0 := raft.global_position.x
	sailor.sprayer.tank.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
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
	_nozzle(p, &"mortar")
	ch.held.clear()
	ch.fill(Mat.STEEL, {}, 5)
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await step(3)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	await step(2)
	check(cl.mode == Climber.LOOSE, "close-blast tap knocks clinging climber to Climber.LOOSE (mode=%d)" % cl.mode)
	check(is_equal_approx(cl.health, Climber.HEALTH), "close-blast does not deal steel slug damage (hp=%.1f)" % cl.health)
	check(ch.total() == 4, "close-blast costs 1 unit regardless of nozzle (amt=%d)" % ch.total())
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
	_nozzle(p, &"mortar")
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 8)
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await step(12)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	await step(2)
	check(ch.total() == 4, "hold >= TAP fires normal mortar (cost 4 -> amt=%d)" % ch.total())
	crate2.queue_free()

	print("wide_coat is priced by what it paints, and siphoning it back gives no more")
	p.global_position = Vector3(-5.0, 2.1, 2.4) # facing the concrete wall the climber was on, 1.6 m off
	p.velocity = Vector3.ZERO
	_nozzle(p, &"wide_coat")
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, Nozzles.WIDE_COAT_PULSE - 1)
	p.look_at_point(Vector3(-5.0, 3.5, 4.0))
	await step(2)
	check(p.sprayer.spray_once() and ch.total() < Nozzles.WIDE_COAT_PULSE - 1, "it fires with less than a pulse in the tank, paying for what it paints")
	ch.fill(Mat.FOAM, {}, Tank.BASE_CAPACITY)
	var spent := 0
	var each: Array[int] = []
	for aim: Vector3 in [Vector3(-5.5, 3.0, 4.0), Vector3(-4.5, 3.0, 4.0), Vector3(-5.0, 4.0, 4.0), Vector3(-5.0, 5.0, 4.0)]:
		p.look_at_point(aim)
		await step(2)
		var before := ch.total()
		p.sprayer.spray_once()
		each.append(before - ch.total())
		spent += before - ch.total()
	await settle(c.world)
	check(each.max() > 1 and each.max() < Nozzles.WIDE_COAT_PULSE, "a pulse on a wall costs what it paints, under a full pulse (%s)" % [each])
	ch.held.clear()
	var got := 0
	for i in 4:
		for x in range(-13, -6):
			for y in range(4, 12):
				p.look_at_point(Vector3(x * 0.5, y * 0.5, 4.0))
				await physics_frame
				got += p.sprayer.siphon_once()
	check(got > 0 and got <= spent, "siphoned back: %d units of the %d spent" % [got, spent])

	print("a cone grown by Heavy Shot is paid for by all it paints")
	p.global_position = Vector3(-5.0, 2.1, 2.4)
	p.velocity = Vector3.ZERO
	p.sprayer.relics.reset()
	p.sprayer.relics.add(&"wide_coat")
	for i in 8:
		p.sprayer.relics.add(&"heavy_shot")
	ch.held.clear()
	stock(p, Mat.FOAM, 200)
	p.look_at_point(Vector3(-5.0, 3.5, 4.0))
	await step(2)
	var before_big := ch.total()
	p.sprayer.spray_once()
	await settle(c.world)
	check(before_big - ch.total() > Nozzles.WIDE_COAT_PULSE, "a cone of radius 4.6 m paints more than a full pulse and pays more than one (%d units)" % (before_big - ch.total()))
	p.queue_free()
