# tests/run.sh rafts
# Sprayed rafts: open-water spawning, growth, sinking dense loads, recoil sailing, seam separation,
# Review Focus 2 (deck vs feet self-guard), Review Focus 3 (MAX_RAFT_VOLUME budget), and 300 m persistence.
extends TestLib

var c: CityWorld


func _clear_bodies() -> void:
	for b in c.bodies.all():
		b.queue_free()
	await step(3)


## Freezes `b` for good. Keeper may have frozen a freshly torn body itself (its ground not meshed yet), and it
## releases whatever carries its mark, so drop the mark too.
func _pin(b: RigidBody3D) -> void:
	b.remove_meta(&"kept_frozen")
	b.freeze = true


## Sets `b` at `at`, square to the world.
func _place(b: RigidBody3D, at: Vector3) -> void:
	b.global_transform = Transform3D(Basis(), at)


func _bounds(b: RigidBody3D) -> AABB:
	return b.global_transform * (b.get_node(^"VoxelMesh") as MeshInstance3D).mesh.get_aabb()


func _top(b: RigidBody3D) -> float:
	return _bounds(b).end.y


## Whether any shape of `a` is within `margin` m of `other` (negative: overlapping by more than that).
func _touching(a: RigidBody3D, other: Object, margin := 0.1) -> bool:
	var space := a.get_world_3d().direct_space_state
	for o in a.get_shape_owners():
		for i in a.shape_owner_get_shape_count(o):
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = a.shape_owner_get_shape(o, i)
			q.transform = a.global_transform * a.shape_owner_get_transform(o)
			q.margin = margin
			q.exclude = [a.get_rid()]
			if space.intersect_shape(q, 16).any(func(h: Dictionary) -> bool: return h.collider == other):
				return true
	return false


func _densities(box: AABB) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for x in range(int(box.size.x * 4.0)):
		for y in range(int(box.size.y * 4.0)):
			for z in range(int(box.size.z * 4.0)):
				out.append(c.world.get_density(box.position + Vector3(x, y, z) * 0.25))
	return out


func _run() -> void:
	c = await city()
	var yaw := c.generator.get_starter_pier_yaw()
	var side := Vector3(-sin(yaw), 0.0, cos(yaw))
	var along := Vector3(cos(yaw), 0.0, sin(yaw))
	var stand := side * 3.0 + Vector3(0.0, 2.1, 0.0)

	print("open-water buoyant spawn vs dense/liquid carriers")
	var p := player(c, stand)
	await step(4)
	var ch := p.sprayer.tank

	# Spray foam onto open water -> spawns a new floating body.
	ch.fill(Mat.FOAM, {}, 30)
	p.look_at_point(side * 10.0)
	await step(2)
	var bodies0 := c.bodies.all().size()
	check(p.sprayer.spray_once(), "sprayed foam toward open water")
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == bodies0 + 1),
		"spraying foam onto open water creates 1 new body (%d -> %d)" % [bodies0, c.bodies.all().size()])
	var foam_raft: RigidBody3D = c.bodies.all()[-1] if c.bodies.all().size() > bodies0 else null
	check(foam_raft != null, "new foam raft body exists")
	if foam_raft == null:
		return
	var ball_mesh := foam_raft.get_node_or_null(^"VoxelMesh") as MeshInstance3D
	if ball_mesh and ball_mesh.mesh and ball_mesh.mesh.get_surface_count() > 0:
		var verts: PackedVector3Array = ball_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var dmin := INF
		var dmax := 0.0
		for v in verts:
			var dv := v.length()
			dmin = minf(dmin, dv)
			dmax = maxf(dmax, dv)
		check(dmin > 0.0 and dmax / dmin < 1.25,
			"spawned foam ball is round, not a cube (ratio=%.3f, [%.3f, %.3f])" % [dmax / maxf(dmin, 0.001), dmin, dmax])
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
	p.global_position = Vector3(foam_raft.global_position.x - side.x * 4.0, 2.1, foam_raft.global_position.z - side.z * 4.0)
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

	# Rapid sweep across open water starting at the raft edge keeps fusing into the single raft.
	await _clear_bodies()
	p.global_position = side * 3.0 + Vector3(0.0, 2.5, 0.0)
	p.velocity = Vector3.ZERO
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 30)
	await step(2)
	for step_i in 6:
		p.look_at_point(side * 10.0 + along * (float(step_i) * 0.55))
		await step(2)
		p.sprayer.spray_once()
		await wait(0.09)
	await wait(1.0)
	await settle(c.world)
	check(c.bodies.all().size() == 1,
		"rapid 0.55 m sweep across water glues into 1 raft (got %d)" % c.bodies.all().size())
	if c.bodies.all().size() == 1:
		var swept_frag := c.bodies.fragment_of(c.bodies.all()[0])
		check(swept_frag.get_volume() > 3.0,
			"swept raft accumulated volume (%.2f > 3.0)" % swept_frag.get_volume())

	# Every solid voxel material seeds a body on open water, buoyant or dense; only the liquids FUEL and WATER do not.
	await _clear_bodies()
	p.global_position = stand
	await step(2)
	var solid_mats: Array[int] = []
	for m in range(Mat.set_().materials.size()):
		if m != Mat.FUEL and m != Mat.WATER:
			solid_mats.append(m)
	check(solid_mats.size() >= 20, "the material set has solid voxel materials to test (%d)" % solid_mats.size())
	for m in solid_mats:
		ch.held.clear()
		ch.fill(m, {}, 5)
		p.look_at_point(side * 10.0 + along * 4.0)
		await step(2)
		var n0 := c.bodies.all().size()
		p.sprayer.spray_once()
		check(await until(2.0, func() -> bool: return c.bodies.all().size() == n0 + 1),
			"solid voxel mat %d spawns a new body on open water" % m)
		await _clear_bodies()
	for m: int in [Mat.FUEL, Mat.WATER]:
		ch.held.clear()
		ch.fill(m, {}, 5)
		p.look_at_point(side * 10.0 + along * 4.0)
		await step(2)
		var n0 := c.bodies.all().size()
		p.sprayer.spray_once()
		await wait(0.6)
		check(c.bodies.all().size() == n0,
			"liquid mat %d on open water creates no body (%d == %d)" % [m, c.bodies.all().size(), n0])

	p.sprayer.relics.add(&"jet")
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 5)
	p.look_at_point(side * 10.0 + along * 4.0)
	await step(2)
	var n_jet0 := c.bodies.all().size()
	p.sprayer.spray_once()
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == n_jet0 + 1),
		"the jet relic spraying foam onto open water creates 1 new body")
	p.sprayer.relics.reset()

	await _clear_bodies()

	print("steel load lowers a small foam raft")
	p.global_position = stand
	await step(2)
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 5)
	p.look_at_point(side * 10.0)
	await step(2)
	p.sprayer.spray_once()
	check(await until(2.0, func() -> bool: return c.bodies.all().size() == 1), "small foam raft spawned")
	var small_raft := c.bodies.all()[0]
	await wait(2.0)
	var y_float := small_raft.global_position.y
	p.global_position = Vector3(small_raft.global_position.x - side.x * 3.5, 2.1, small_raft.global_position.z - side.z * 3.5)
	await step(2)
	ch.held.clear()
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
	c.flotsam.set_physics_process(false)
	for n in c.debris.get_children():
		if n.has_meta(&"floating_chunk"):
			n.queue_free()
	await step(2)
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
	ch.held.clear()
	ch.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
	p.sprayer.relics.reset()
	var z0 := sail_raft.global_position.z
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await wait(2.0)
	var z_cruise := sail_raft.global_position.z
	await wait(2.0)
	var cruise_speed := (sail_raft.global_position.z - z_cruise) / 2.0
	p.intent = {"move": Vector2.ZERO, "spray": false}
	var sailed := sail_raft.global_position.z - z0
	check(sailed >= 3.0, "holding Stream with water backward for 4 s sails raft >= 3 m forward (dz=%.2f m)" % sailed)
	check(cruise_speed >= 6.5 and cruise_speed <= 8.0,
		"Day-1 Stream water raft speed is ~6.5-8.0 m/s (%.2f m/s)" % cruise_speed)
	await _clear_bodies()

	print("raft touching terrain: a shot at the seam grows the raft and leaves the terrain alone")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.8, 0.4, 0.8), Mat.FOAM, true)
	await settle(c.world)
	var seam_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.9, 0.5, 0.9), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(1.2, 0.7, 1.2), 250, true)
	await settle(c.world)
	_pin(seam_raft)
	var probe: Dictionary = c.world.raycast(side * 8.0 + Vector3(0.0, 0.6, 0.0), -side, 8.0)
	var face_dist := 3.75
	if not probe.is_empty():
		face_dist = (probe.position as Vector3).dot(side)
	_place(seam_raft, side * 10.0 + Vector3(0.0, 0.6, 0.0))
	await step(2)
	var seam_bounds := _bounds(seam_raft)
	var min_proj := INF
	for i in 8:
		var corner := seam_bounds.position + Vector3(
			seam_bounds.size.x if i & 1 else 0.0,
			seam_bounds.size.y if i & 2 else 0.0,
			seam_bounds.size.z if i & 4 else 0.0)
		min_proj = minf(min_proj, corner.dot(side))
	seam_raft.global_position -= side * (min_proj - face_dist)
	await step(3)
	check(_touching(seam_raft, c.world), "raft touches the foundation before the seam shot")
	var seam_frag := c.bodies.fragment_of(seam_raft)
	var seam_vol := seam_frag.get_volume()
	var face_center := side * (face_dist - 0.5)
	var seam_box := AABB(Vector3(face_center.x - 1.0, -0.5, face_center.z - 2.0), Vector3(2.0, 3.0, 4.0))
	var seam_terrain := _densities(seam_box)
	p.global_position = side * (face_dist - 0.3) + Vector3(0.0, 2.1, 0.0)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(side * (face_dist + 0.5) + Vector3(0.0, _top(seam_raft), 0.0))
	await step(2)
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 10)
	check(p.sprayer.spray_once(), "fired at the raft/terrain seam")
	await wait(0.4)
	await settle(c.world)
	check(seam_frag.get_volume() > seam_vol, "seam shot grew the targeted raft (%.2f -> %.2f)" % [seam_vol, seam_frag.get_volume()])
	check(_densities(seam_box) == seam_terrain, "seam shot left terrain density unchanged")
	check(c.bodies.fragment_of(seam_raft) == seam_frag and _touching(seam_raft, c.world),
		"raft keeps its own fragment and still touches the terrain")
	var along_before := seam_raft.global_position.dot(side)
	seam_raft.freeze = false
	seam_raft.sleeping = false
	seam_raft.apply_central_impulse(side * 1000.0)
	await wait(0.5)
	check(seam_raft.global_position.dot(side) > along_before + 0.3,
		"raft touching terrain still slides freely away (dx=%.2f m)" % (seam_raft.global_position.dot(side) - along_before))
	await _clear_bodies()

	print("two touching rafts: a shot at the seam grows only the targeted one")
	var rafts: Array[RigidBody3D] = []
	for i in 2:
		c.world.build_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.8, 0.4, 0.8), Mat.FOAM, true)
		await settle(c.world)
		var r := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(0.9, 0.5, 0.9), 250)
		c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 4.0, 0.0)), Vector3(1.2, 0.7, 1.2), 250, true)
		await settle(c.world)
		_pin(r)
		_place(r, Vector3(12.0 + 4.0 * i, 0.6, 0.0))
		rafts.append(r)
	await step(2)
	_place(rafts[1], rafts[0].global_position + Vector3(0.0, 0.0, 6.0))
	await step(2)
	var box0 := _bounds(rafts[0])
	rafts[1].global_position += Vector3(box0.end.x - _bounds(rafts[1]).position.x, 0.0, -6.0)
	await step(3)
	check(_touching(rafts[0], rafts[1]), "the two rafts are in contact before the shot")
	var frag_a := c.bodies.fragment_of(rafts[0])
	var frag_b := c.bodies.fragment_of(rafts[1])
	var vol_a := frag_a.get_volume()
	var vol_b := frag_b.get_volume()
	p.global_position = Vector3(box0.end.x - 0.3, 2.5, -3.0)
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(Vector3(box0.end.x - 0.4, box0.end.y, 0.0))
	await step(2)
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 10)
	var two_before := c.bodies.all().size()
	check(p.sprayer.spray_once(), "fired at the raft/raft seam")
	await wait(0.4)
	await settle(c.world)
	check(frag_a.get_volume() > vol_a, "seam shot grew the targeted raft (%.2f -> %.2f)" % [vol_a, frag_a.get_volume()])
	check(is_equal_approx(frag_b.get_volume(), vol_b), "the other raft is unchanged (%.2f == %.2f)" % [frag_b.get_volume(), vol_b])
	check(c.bodies.all().size() == two_before and c.bodies.fragment_of(rafts[0]) == frag_a
		and c.bodies.fragment_of(rafts[1]) == frag_b and _touching(rafts[0], rafts[1]),
		"two rafts stay separate fragments, in contact")
	await _clear_bodies()

	print("a shot at an awash raft grows it instead of spawning a second one")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(1.5, 0.25, 1.5), Mat.FOAM, true)
	await settle(c.world)
	var awash := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(1.6, 0.4, 1.6), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 5.0, 0.0)), Vector3(2.0, 0.6, 2.0), 250, true)
	await settle(c.world)
	_pin(awash)
	var awash_at := side * 7.0
	_place(awash, awash_at + Vector3(0.0, -0.6, 0.0))
	await step(2)
	awash.global_position.y += (c.flood.level - 0.4) - _top(awash)
	await step(3)
	var awash_frag := c.bodies.fragment_of(awash)
	p.global_position = stand
	p.velocity = Vector3.ZERO
	await step(2)
	# read once: after the foam shot, _top is the bump it built, not the deck
	var awash_y := awash.global_position.y
	var deck_y := _top(awash)
	for m: int in [Mat.FOAM, Mat.STEEL]:
		check(deck_y < c.flood.level, "deck is below water (%.2f)" % deck_y)
		p.look_at_point(Vector3(awash_at.x, deck_y, awash_at.z) + along * (0.0 if m == Mat.FOAM else 1.0)) # steel: bare deck beside the foam
		await step(2)
		ch.held.clear()
		ch.fill(m, {}, 10)
		var v0 := awash_frag.get_volume()
		var n0 := c.bodies.all().size()
		p.sprayer.spray_once()
		await wait(0.6)
		await settle(c.world)
		check(c.bodies.all().size() == n0 and awash_frag.get_volume() > v0,
			"mat %d on an awash deck grows it (bodies %d==%d, vol %.2f->%.2f)" % [
				m, c.bodies.all().size(), n0, v0, awash_frag.get_volume()])
		awash.global_position.y = awash_y # building may have moved the body
		await step(3)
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
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 10)
	var deck_vol0 := deck_frag.get_volume()
	var amt_deck0 := ch.total()
	p.look_at_point(p.global_position + Vector3(1.0, 0.0, 0.0))
	await step(2)
	check(p.sprayer.spray_once(), "sprayed deck 1.0 m from feet")
	await wait(0.4)
	await settle(c.world)
	check(ch.total() == amt_deck0 - 1 and deck_frag.get_volume() > deck_vol0,
		"deck shot 1.0 m from feet builds (amt %d->%d, vol %.2f->%.2f)" % [amt_deck0, ch.total(), deck_vol0, deck_frag.get_volume()])

	var deck_vol1 := deck_frag.get_volume()
	var amt_feet0 := ch.total()
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	p.sprayer.spray_once()
	await wait(0.3)
	await settle(c.world)
	check(ch.total() == amt_feet0 and is_equal_approx(deck_frag.get_volume(), deck_vol1),
		"straight-down shot at feet refunds without building (amt=%d==%d, vol=%.2f==%.2f)" % [ch.total(), amt_feet0, deck_frag.get_volume(), deck_vol1])
	await _clear_bodies()

	print("Review Focus 3: MAX_RAFT_VOLUME budget refunds and leaves raft unchanged")
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.0, 0.5, 6.0), Mat.FOAM, true)
	await settle(c.world)
	var max_raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.2, 0.7, 6.2), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(0.0, 6.0, 0.0)), Vector3(5.6, 1.0, 6.6), 250, true)
	await settle(c.world)
	max_raft.global_position = side * 18.2 + Vector3(0.0, 0.8, 0.0)
	await wait(0.5)
	var max_frag := c.bodies.fragment_of(max_raft)
	check(max_frag.get_volume() >= SiphonSprayer.MAX_RAFT_VOLUME,
		"test raft is at/over MAX_RAFT_VOLUME (%.2f >= %.2f)" % [max_frag.get_volume(), SiphonSprayer.MAX_RAFT_VOLUME])
	p.global_position = stand
	p.velocity = Vector3.ZERO
	await step(2)
	p.look_at_point(max_raft.global_position + Vector3(0.0, 0.2, 0.0))
	await step(2)
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 10)
	var max_vol0 := max_frag.get_volume()
	var amt_max0 := ch.total()
	check(p.sprayer.spray_once(), "fired shot at maxed raft")
	await wait(0.8)
	await settle(c.world)
	check(ch.total() == amt_max0 and is_equal_approx(max_frag.get_volume(), max_vol0),
		"shot at MAX_RAFT_VOLUME refunds and leaves raft unchanged (amt=%d==%d, vol=%.2f==%.2f)" % [
			ch.total(), amt_max0, max_frag.get_volume(), max_vol0])
	await _clear_bodies()

	print("spawn never touches terrain and holds only the sprayed material")
	c.world.build_box(Transform3D(Basis(), Vector3(-12.0, 6.0, 0.0)), Vector3(1.0, 1.0, 1.0), Mat.CONCRETE, true)
	await settle(c.world)
	var pad := AABB(Vector3(-13.5, 4.5, -1.5), Vector3(3.5, 3.5, 3.5))
	var pad0 := _densities(pad)
	var edits := [0]
	var count_edit := func(_a: AABB, _r: Dictionary) -> void: edits[0] += 1
	c.world.terrain_edited.connect(count_edit)
	var diag := c.bodies.spawn(Vector3(-11.0, 7.0, 1.0) + Vector3.ONE * 0.5, 0.5, Mat.FOAM)
	await settle(c.world)
	check(diag != null and c.bodies.fragment_of(diag).get_materials().keys() == [Mat.FOAM],
		"diagonal-corner raft holds only foam (%s)" % [c.bodies.fragment_of(diag).get_materials() if diag else null])
	check(_densities(pad) == pad0 and edits[0] == 0, "diagonal-corner spawn leaves terrain unchanged (%d edits)" % edits[0])
	await _clear_bodies()

	print("a raft ends up where it fits, or nowhere")
	var wall_at := Vector3(-10.8, 6.0, 0.0) # 0.2 m off the pad's +x face
	var flush := c.bodies.spawn(wall_at, 0.5, Mat.FOAM)
	check(flush != null, "spawn beside a wall succeeds")
	if flush != null:
		flush.freeze = true
		await step(2)
		check(_bounds(flush).position.x >= -11.1 and flush.global_position.distance_to(wall_at) <= 1.26,
			"raft is clear of the wall, nudged at most its size (min x %.2f, moved %.2f)" % [
				_bounds(flush).position.x, flush.global_position.distance_to(wall_at)])
		var twin := c.bodies.spawn(flush.global_position, 0.5, Mat.FOAM)
		check(twin != null, "spawn on top of a raft succeeds")
		if twin != null:
			twin.freeze = true
			await step(2)
			check(not _touching(twin, flush, -0.05) and twin.global_position.distance_to(flush.global_position) <= 1.26,
				"second raft does not overlap the first (moved %.2f)" % twin.global_position.distance_to(flush.global_position))
	check(c.bodies.spawn(Vector3(0.0, -2.0, 0.0), 0.5, Mat.FOAM) == null, "spawn buried in the foundation fails")
	check(_densities(pad) == pad0 and edits[0] == 0, "none of those spawns wrote terrain")
	c.world.terrain_edited.disconnect(count_edit)
	await _clear_bodies()

	print("state carried onto open water reaches the new raft's voxels")
	for carried: Array in [[Mat.TIMBER, {"temperature": 700.0, "fire_strength": 1.0}, "temperature", 50.0],
			[Mat.FOAM, {"temperature": -40.0, "frost": 1.0}, "frost", 0.3]]:
		p.global_position = stand
		p.velocity = Vector3.ZERO
		p.look_at_point(side * 10.0)
		await step(2)
		ch.held.clear()
		ch.fill(carried[0], carried[1], 5)
		await step(2)
		p.sprayer.spray_once()
		check(await until(2.0, func() -> bool: return p.sprayer._projectiles.is_empty()), "shot resolved")
		check(await until(2.0, func() -> bool:
			for b in c.bodies.all():
				var f := c.bodies.fragment_of(b)
				if f != null and f.get_materials().has(carried[0]):
					return true
			return false), "raft spawned with carried state")
		var field: String = carried[2]
		check(await until(3.0, func() -> bool:
			for b in c.bodies.all():
				if not is_instance_valid(b):
					continue
				var f := c.bodies.fragment_of(b)
				if f == null or not f.get_materials().has(carried[0]):
					continue
				var chem = f.get_chemistry(b.global_position + Vector3.ONE * 0.05)
				if chem != null and float(chem.get(field, 0.0)) > float(carried[3]):
					return true
			return false),
			"new raft's voxels carry %s" % field)
		await _clear_bodies()
		await step(60) # the stamp outlives the raft; let it expire before the next one

	print("raft cap: a spray that would make one raft too many is refunded")
	p.global_position = stand
	p.velocity = Vector3.ZERO
	for i in Bodies.MAX_BODIES: # all within Bodies.ROOM of the player, so none is retired to make room
		var b := c.bodies.spawn(Vector3(-24.0 + 2.0 * (i % 8), 20.0, -10.0 + 2.0 * floori(i / 8.0)), 0.5, Mat.FOAM)
		if b != null:
			b.freeze = true
	check(c.bodies.all().size() == Bodies.MAX_BODIES, "filled to the cap (%d)" % c.bodies.all().size())
	ch.held.clear()
	ch.fill(Mat.FOAM, {}, 5)
	p.look_at_point(side * 10.0)
	await step(2)
	var amt_cap := ch.total()
	check(p.sprayer.spray_once(), "fired at open water at the cap")
	await until(2.0, func() -> bool: return p.sprayer._projectiles.is_empty())
	await step(2)
	check(c.bodies.all().size() == Bodies.MAX_BODIES and ch.total() == amt_cap,
		"no new raft past the cap and the unit is refunded (bodies %d, amt %d==%d)" % [c.bodies.all().size(), ch.total(), amt_cap])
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
