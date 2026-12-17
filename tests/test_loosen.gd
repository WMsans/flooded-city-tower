# tests/run.sh loosen
# Bounded 6-connected loosening after dig_box and fire burn-out; grounded and half-dug structures stay terrain.
extends TestLib


func _dominant_mat(frag: VoxelFragment) -> int:
	var best := -1
	var most := 0.0
	var mats := frag.get_materials()
	for id: int in mats:
		var v := float(mats[id])
		if v > most:
			most = v
			best = id
	return best


func _run() -> void:
	var c := await city()
	var world := c.world
	var bodies := c.bodies

	var made_bodies: Array[RigidBody3D] = []
	var made_y: Dictionary = {}
	var loosened_batches: Array[Array] = []
	bodies.body_made.connect(func(b: RigidBody3D, _f: VoxelFragment) -> void:
		made_bodies.append(b)
		made_y[b] = b.global_position.y)
	world.loosened.connect(func(fragments: Array) -> void:
		loosened_batches.append(fragments))

	print("dig_box loosens hanging steel beam")
	world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, -5.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(-4.0, 5.5, -5.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	world.build_box(Transform3D(Basis(), Vector3(-1.5, 5.5, -5.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)

	var before := bodies.all().size()
	made_bodies.clear()
	loosened_batches.clear()
	world.dig_box(Transform3D(Basis(), Vector3(-4.0, 5.5, -5.0)), Vector3(0.5, 0.5, 0.5), 250, true)

	check(await until(2.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"dig_box timber produces a body within 2 s (%d -> %d)" % [before, bodies.all().size()])
	check(not loosened_batches.is_empty(), "VoxelWorld.loosened signal emitted")
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		var y0 := float(made_y.get(b, b.global_position.y))
		check(await until(2.0, func() -> bool: return not is_instance_valid(b) or y0 - b.global_position.y >= 1.0),
			"loosened beam falls at least 1 m (dropped %.2f m)" % (y0 - b.global_position.y))
		check(world.get_density(Vector3(-1.5, 5.5, -5.0)) < 0.5, "loosened beam removed from terrain")
		if is_instance_valid(b):
			b.queue_free()
	await step(3)

	print("impact shatter loosens hanging steel beam")
	world.build_box(Transform3D(Basis(), Vector3(-6.0, 4.0, 0.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(-5.0, 5.5, 0.0)), Vector3(0.5, 0.5, 0.5), Mat.GLASS, true)
	world.build_box(Transform3D(Basis(), Vector3(-2.5, 5.5, 0.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.impact(Vector3(-5.0, 5.5, 0.0), 100.0)
	check(await until(2.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"impact on glass support loosens hanging steel beam (%d -> %d)" % [before, bodies.all().size()])
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"impact-loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		if is_instance_valid(b):
			b.queue_free()
	await step(3)

	print("explode loosens hanging steel beam")
	world.build_box(Transform3D(Basis(), Vector3(1.5, 4.0, 0.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(2.5, 5.5, 0.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	world.build_box(Transform3D(Basis(), Vector3(5.0, 5.5, 0.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.explode(Vector3(2.5, 5.5, 0.0), 1.0, 1, 0.0)
	check(await until(2.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"explode on timber support loosens hanging steel beam (%d -> %d)" % [before, bodies.all().size()])
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"explode-loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		if is_instance_valid(b):
			b.queue_free()
	await step(3)

	print("half-dug pillar stays terrain")
	world.build_box(Transform3D(Basis(), Vector3(5.0, 4.0, -5.0)), Vector3(1.0, 2.0, 1.0), Mat.CONCRETE, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.dig_box(Transform3D(Basis(), Vector3(4.25, 4.0, -5.0)), Vector3(0.75, 0.5, 1.2), 250, true)
	await settle(world)
	await wait(1.0)
	check(bodies.all().size() == before and made_bodies.is_empty(),
		"half-dug pillar does not loosen (%d -> %d)" % [before, bodies.all().size()])
	check(world.get_density(Vector3(5.5, 5.5, -5.0)) > 0.5, "half-dug pillar stays terrain")

	print("beam resting on ground pillar does not loosen")
	world.build_box(Transform3D(Basis(), Vector3(3.0, 4.0, 5.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(4.0, 5.5, 5.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	world.build_box(Transform3D(Basis(), Vector3(5.5, 5.5, 5.0)), Vector3(1.0, 0.5, 0.5), Mat.STEEL, true)
	world.build_box(Transform3D(Basis(), Vector3(6.0, 3.5, 5.0)), Vector3(0.5, 1.5, 0.5), Mat.CONCRETE, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.dig_box(Transform3D(Basis(), Vector3(4.0, 5.5, 5.0)), Vector3(0.5, 0.5, 0.5), 250, true)
	await settle(world)
	await wait(1.0)
	check(bodies.all().size() == before and made_bodies.is_empty(),
		"grounded beam does not loosen (%d -> %d)" % [before, bodies.all().size()])
	check(world.get_density(Vector3(5.5, 5.5, 5.0)) > 0.5, "grounded beam stays terrain")

	print("burning timber loosens hanging steel beam")
	world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, 5.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(-4.0, 5.5, 5.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	world.build_box(Transform3D(Basis(), Vector3(-1.5, 5.5, 5.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	# Timber (12 s) -> Char (20 s) -> air takes ~33 s total.
	world.add_element_sphere(Vector3(-4.0, 5.5, 5.0), 1.0, {"temperature": 900.0, "fire_strength": 1.0}, 45.0, 20.0)
	check(await until(45.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"burning timber produces a loosened body (%d -> %d)" % [before, bodies.all().size()])
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"fire-loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		var y0 := float(made_y.get(b, b.global_position.y))
		check(await until(2.0, func() -> bool: return not is_instance_valid(b) or y0 - b.global_position.y >= 1.0),
			"fire-loosened beam falls at least 1 m (dropped %.2f m)" % (y0 - b.global_position.y))
		if is_instance_valid(b):
			b.queue_free()
	await step(3)

	print("water build inside loosen box does not prevent loosening")
	world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, -7.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(-4.0, 5.5, -7.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	world.build_box(Transform3D(Basis(), Vector3(-1.5, 5.5, -7.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.dig_box(Transform3D(Basis(), Vector3(-4.0, 5.5, -7.0)), Vector3(0.5, 0.5, 0.5), 250, true)
	var water_res := world.build_sphere(Vector3(-1.5, 5.5, -7.0), 2.1, Mat.WATER)
	check(bool(water_res.get("changed", false)), "water build_sphere inside loosen box changed terrain")
	check(await until(2.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"water build inside loosen box still loosens beam (%d -> %d)" % [before, bodies.all().size()])
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"water-test loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		check(world.get_density(Vector3(-1.5, 5.5, -7.0)) < 0.5, "water-test beam removed from terrain")
		if is_instance_valid(b):
			b.queue_free()
	await step(3)

	print("erase -> build -> same-box erase before step still loosens")
	world.build_box(Transform3D(Basis(), Vector3(-5.0, 4.0, 7.0)), Vector3(0.5, 2.0, 0.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(-4.0, 5.5, 7.0)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(world)
	before = bodies.all().size()
	made_bodies.clear()
	world.dig_box(Transform3D(Basis(), Vector3(-4.0, 5.5, 7.0)), Vector3(0.5, 0.5, 0.5), 250, true)
	world.build_box(Transform3D(Basis(), Vector3(-2.5, 5.5, 7.0)), Vector3(2.0, 0.5, 0.5), Mat.STEEL, true)
	world.dig_box(Transform3D(Basis(), Vector3(-4.0, 5.5, 7.0)), Vector3(0.5, 0.5, 0.5), 250, true)
	check(await until(2.0, func() -> bool: return bodies.all().size() > before and not made_bodies.is_empty()),
		"erase -> build -> same-box erase loosens rebuilt beam (%d -> %d)" % [before, bodies.all().size()])
	if not made_bodies.is_empty():
		var b := made_bodies[0]
		var frag := bodies.fragment_of(b)
		check(frag != null and _dominant_mat(frag) == Mat.STEEL,
			"rebuilt-beam loosened fragment is mostly Mat.STEEL (mat=%d)" % (_dominant_mat(frag) if frag else -1))
		check(world.get_density(Vector3(-2.0, 5.5, 7.0)) < 0.5, "rebuilt disconnected beam removed from terrain")
		if is_instance_valid(b):
			b.queue_free()
