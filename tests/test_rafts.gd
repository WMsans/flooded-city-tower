# tests/run.sh rafts
# Sprayed rafts: open-water spawning, growth, sinking dense loads, recoil sailing, seam separation,
# Review Focus 2 (deck vs feet self-guard), Review Focus 3 (MAX_RAFT_VOLUME budget), and 300 m persistence.
extends TestLib

var c: CityWorld


func _clear_bodies() -> void:
	for b in c.bodies.all():
		b.queue_free()
	await step(3)


func _run() -> void:
	c = await city()

	print("open-water buoyant spawn vs dense/liquid carriers")
	var p := player(c, Vector3(6.8, 2.1, 0.0))
	await step(4)
	var ch := p.sprayer.chambers[0]

	# Spray foam onto open water -> spawns a new floating body.
	ch.fill(Mat.FOAM, {}, 30)
	p.look_at_point(Vector3(12.5, 0.0, 0.0))
	await step(2)
	var bodies0 := c.bodies.all().size()
	check(p.sprayer.spray_once(), "sprayed foam toward open water")
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == bodies0 + 1),
		"spraying foam onto open water creates 1 new body (%d -> %d)" % [bodies0, c.bodies.all().size()])
	var foam_raft: RigidBody3D = c.bodies.all()[-1] if c.bodies.all().size() > bodies0 else null
	check(foam_raft != null, "new foam raft body exists")
	if foam_raft == null:
		return
	await wait(3.0)
	var foam_mesh := foam_raft.get_node_or_null(^"VoxelMesh") as MeshInstance3D
	var foam_bottom := (foam_raft.global_transform * foam_mesh.get_aabb()).position.y if foam_mesh else foam_raft.global_position.y
	check(is_instance_valid(foam_raft) and foam_bottom <= c.flood.level
		and absf(foam_raft.global_position.y - c.flood.level) <= 0.65,
		"foam raft floats at flood surface after 3 s (y=%.2f, bottom=%.2f)" % [
			foam_raft.global_position.y if is_instance_valid(foam_raft) else -999.0, foam_bottom])

	# 10 more foam shots onto it grow the same body.
	var frag := c.bodies.fragment_of(foam_raft)
	var vol0 := frag.get_volume()
	var count_before_grow := c.bodies.all().size()
	p.global_position = Vector3(foam_raft.global_position.x - 4.0, 2.1, foam_raft.global_position.z)
	await step(2)
	for _i in 10:
		p.look_at_point(foam_raft.global_position + Vector3.UP * 0.2)
		await step(2)
		check(p.sprayer.spray_once(), "foam growth shot %d fired" % (_i + 1))
		await wait(0.22)
	await settle(c.world)
	await wait(0.5)
	check(c.bodies.all().size() == count_before_grow,
		"10 more foam shots keep bodies.all().size() unchanged (%d == %d)" % [c.bodies.all().size(), count_before_grow])
	check(frag.get_volume() > vol0 + 1.0,
		"10 foam shots grew the raft volume (%.2f -> %.2f)" % [vol0, frag.get_volume()])

	# Other buoyant raft solids (TIMBER, RUBBER, ICE) also spawn floating bodies on open water; FUEL, WATER, STEEL do not.
	await _clear_bodies()
	p.global_position = Vector3(6.8, 2.1, -4.0)
	await step(2)
	var open_z := [-10.0, -5.0, 0.0]
	var buoyant_mats: Array[int] = [Mat.TIMBER, Mat.RUBBER, Mat.ICE]
	for idx in buoyant_mats.size():
		var m := buoyant_mats[idx]
		ch.take(Chamber.CAPACITY)
		ch.fill(m, {}, 5)
		p.look_at_point(Vector3(12.5, 0.0, open_z[idx]))
		await step(2)
		var n0 := c.bodies.all().size()
		p.sprayer.spray_once()
		check(await until(2.0, func() -> bool: return c.bodies.all().size() == n0 + 1),
			"buoyant solid mat %d spawns a new body on open water" % m)
	for m: int in [Mat.FUEL, Mat.WATER, Mat.STEEL]:
		ch.take(Chamber.CAPACITY)
		ch.fill(m, {}, 5)
		p.look_at_point(Vector3(12.5, 0.0, 5.0))
		await step(2)
		var n0 := c.bodies.all().size()
		p.sprayer.spray_once()
		await wait(0.6)
		check(c.bodies.all().size() == n0,
			"non-raft mat %d on open water creates no body (%d == %d)" % [m, c.bodies.all().size(), n0])

	p.sprayer.add_nozzle(&"jet")
	while p.sprayer.nozzle != &"jet":
		p.sprayer.cycle_nozzle()
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 5)
	p.look_at_point(Vector3(12.5, 0.0, 5.0))
	await step(2)
	var n_jet0 := c.bodies.all().size()
	p.sprayer.spray_once()
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == n_jet0 + 1),
		"jet nozzle spraying foam onto open water creates 1 new body")
	while p.sprayer.nozzle != &"stream":
		p.sprayer.cycle_nozzle()

	await _clear_bodies()

	print("steel load lowers a small foam raft")
	p.global_position = Vector3(6.8, 2.1, 0.0)
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 5)
	p.look_at_point(Vector3(12.5, 0.0, 0.0))
	await step(2)
	p.sprayer.spray_once()
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == 1), "small foam raft spawned")
	var small_raft := c.bodies.all()[0]
	await wait(2.0)
	var y_float := small_raft.global_position.y
	p.global_position = Vector3(small_raft.global_position.x - 3.5, 2.1, small_raft.global_position.z)
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.STEEL, {}, 10)
	for _i in 6:
		p.look_at_point(small_raft.global_position + Vector3.UP * 0.2)
		await step(2)
		p.sprayer.spray_once()
		await wait(0.1)
	check(await until(3.0, func() -> bool: return not is_instance_valid(small_raft) or small_raft.global_position.y <= y_float - 0.1),
		"6 steel shots lower small foam raft >= 0.1 m (%.2f -> %.2f)" % [
			y_float, small_raft.global_position.y if is_instance_valid(small_raft) else -99.0])
	await _clear_bodies()

	print("sailing by Stream water recoil")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(1.5, 0.25, 1.5), Mat.FOAM, true)
	await settle(c.world)
	var sail_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(1.6, 0.4, 1.6), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(2.0, 0.6, 2.0), 250, true)
	await settle(c.world)
	sail_raft.global_position = Vector3(20.0, 0.5, 0.0)
	await wait(1.0)
	p.global_position = sail_raft.global_position + Vector3(0.0, 0.5, 0.0)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0 # look along -Z so water recoil pushes raft along +Z
	p.camera.rotation.x = 0.0
	check(await until(2.0, func() -> bool: return p.floor_collider() == sail_raft), "player stands on raft before sailing")
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.WATER, {}, Chamber.CAPACITY)
	while p.sprayer.nozzle != &"stream":
		p.sprayer.cycle_nozzle()
	var z0 := sail_raft.global_position.z
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await wait(3.0)
	p.intent = {"move": Vector2.ZERO, "spray": false}
	var sailed := sail_raft.global_position.z - z0
	check(sailed >= 3.0, "holding Stream with water backward for 3 s sails raft >= 3 m forward (dz=%.2f m)" % sailed)
	await _clear_bodies()

	print("raft touching terrain stays separate at seam")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.8, 0.4, 0.8), Mat.FOAM, true)
	await settle(c.world)
	var seam_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.9, 0.5, 0.9), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(1.2, 0.7, 1.2), 250, true)
	await settle(c.world)
	seam_raft.global_position = Vector3(8.85, 0.6, 0.0)
	await wait(0.5)
	p.global_position = Vector3(6.5, 2.1, 0.0)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(Vector3(8.05, 0.6, 0.0))
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 10)
	var seam_frag := c.bodies.fragment_of(seam_raft)
	p.sprayer.spray_once()
	await wait(0.4)
	await settle(c.world)
	check(is_instance_valid(seam_raft) and c.bodies.fragment_of(seam_raft) == seam_frag and c.bodies.fragment_of(c.world) == null,
		"raft touching terrain keeps its own fragment after seam shot")
	var x_before_push := seam_raft.global_position.x
	seam_raft.apply_central_impulse(Vector3(1000.0, 0.0, 0.0))
	await wait(0.5)
	check(seam_raft.global_position.x > x_before_push + 0.3,
		"raft touching terrain still slides freely away (dx=%.2f m)" % (seam_raft.global_position.x - x_before_push))

	# Two touching rafts also stay separate after a shot at their seam.
	var raft_b := c.bodies.spawn(Vector3(16.0, 0.6, 0.0), 0.7, Mat.FOAM)
	seam_raft.global_position = Vector3(14.5, 0.6, 0.0)
	await wait(0.3)
	p.global_position = Vector3(15.25, 2.5, -3.5)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(Vector3(15.25, 0.6, 0.0))
	await step(2)
	var frag_b := c.bodies.fragment_of(raft_b)
	var two_before := c.bodies.all().size()
	p.sprayer.spray_once()
	await wait(0.4)
	await settle(c.world)
	check(c.bodies.all().size() == two_before and c.bodies.fragment_of(seam_raft) == seam_frag and c.bodies.fragment_of(raft_b) == frag_b,
		"two touching rafts keep separate fragments after seam shot")
	await _clear_bodies()

	print("Review Focus 2: deck build 1.0 m from feet vs straight-down feet refund")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(2.0, 0.25, 2.0), Mat.FOAM, true)
	await settle(c.world)
	var deck_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(2.1, 0.4, 2.1), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(2.4, 0.6, 2.4), 250, true)
	await settle(c.world)
	deck_raft.global_position = Vector3(20.0, 0.5, 0.0)
	await wait(1.0)
	p.global_position = deck_raft.global_position + Vector3(0.0, 0.5, 0.0)
	p.velocity = Vector3.ZERO
	check(await until(2.0, func() -> bool: return p.floor_collider() == deck_raft), "player stands on deck raft")
	var deck_frag := c.bodies.fragment_of(deck_raft)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 10)
	var deck_vol0 := deck_frag.get_volume()
	var amt_deck0 := ch.amount
	p.look_at_point(p.global_position + Vector3(1.0, 0.0, 0.0))
	await step(2)
	check(p.sprayer.spray_once(), "sprayed deck 1.0 m from feet")
	await wait(0.4)
	await settle(c.world)
	check(ch.amount == amt_deck0 - 1 and deck_frag.get_volume() > deck_vol0,
		"deck shot 1.0 m from feet builds (amt %d->%d, vol %.2f->%.2f)" % [amt_deck0, ch.amount, deck_vol0, deck_frag.get_volume()])

	var deck_vol1 := deck_frag.get_volume()
	var amt_feet0 := ch.amount
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	p.sprayer.spray_once()
	await wait(0.3)
	await settle(c.world)
	check(ch.amount == amt_feet0 and is_equal_approx(deck_frag.get_volume(), deck_vol1),
		"straight-down shot at feet refunds without building (amt=%d==%d, vol=%.2f==%.2f)" % [ch.amount, amt_feet0, deck_frag.get_volume(), deck_vol1])
	await _clear_bodies()

	print("Review Focus 3: MAX_RAFT_VOLUME budget refunds and leaves raft unchanged")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.0, 0.5, 6.0), Mat.FOAM, true)
	await settle(c.world)
	var max_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.2, 0.7, 6.2), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.6, 1.0, 6.6), 250, true)
	await settle(c.world)
	max_raft.global_position = Vector3(22.0, 0.8, 0.0)
	await wait(0.5)
	var max_frag := c.bodies.fragment_of(max_raft)
	check(max_frag.get_volume() >= SiphonSprayer.MAX_RAFT_VOLUME,
		"test raft is at/over MAX_RAFT_VOLUME (%.2f >= %.2f)" % [max_frag.get_volume(), SiphonSprayer.MAX_RAFT_VOLUME])
	p.global_position = Vector3(6.8, 2.1, 0.0)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(max_raft.global_position + Vector3(0.0, 0.2, 0.0))
	await step(2)
	ch.take(Chamber.CAPACITY)
	ch.fill(Mat.FOAM, {}, 10)
	var max_vol0 := max_frag.get_volume()
	var amt_max0 := ch.amount
	check(p.sprayer.spray_once(), "fired shot at maxed raft")
	await wait(0.8)
	await settle(c.world)
	check(ch.amount == amt_max0 and is_equal_approx(max_frag.get_volume(), max_vol0),
		"shot at MAX_RAFT_VOLUME refunds and leaves raft unchanged (amt=%d==%d, vol=%.2f==%.2f)" % [
			ch.amount, amt_max0, max_frag.get_volume(), max_vol0])
	await _clear_bodies()

	print("persistence: raft 300 m from player keeps floating for 20 s")
	p.global_position = Vector3(0.0, 2.5, 0.0)
	p.active = false
	var far_raft := c.bodies.spawn(Vector3(16.0, 0.3, 0.0), 0.8, Mat.FOAM)
	check(far_raft != null, "spawned raft for far persistence check")
	if far_raft == null:
		return
	far_raft.global_position = Vector3(300.0, 0.3, 300.0)
	await step(2)
	check(not c.world.is_area_ready(AABB(far_raft.global_position - Vector3.ONE, Vector3.ONE * 2.0), true),
		"no terrain collision at 300 m raft location")
	await wait(20.0)
	check(is_instance_valid(far_raft) and not far_raft.freeze and not far_raft.has_meta(&"kept_frozen")
		and absf(far_raft.global_position.y - c.flood.level) <= 1.0,
		"far raft stays unfrozen within 1 m of flood after 20 s (freeze=%s, y=%.2f)" % [
			far_raft.freeze if is_instance_valid(far_raft) else true,
			far_raft.global_position.y if is_instance_valid(far_raft) else -999.0])
	p.queue_free()
