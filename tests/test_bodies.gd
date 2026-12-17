# tests/run.sh bodies
# Fragment-body layer: tear, spawn, split, burn-out, contact signal, and brittle shatter.
extends TestLib


func _run() -> void:
	var world := VoxelWorld.new()
	world.cell_size = 0.5
	world.bounds_size = Vector3i(8, 4, 8)
	world.material_set = load(MATERIALS)
	_root.add_child(world)
	world.reset()
	var viewer := VoxelViewer.new()
	viewer.chemistry_distance = 40.0
	viewer.position = Vector3(32, 16, 32)
	_root.add_child(viewer)

	var bodies := Bodies.new()
	bodies.world = world
	bodies.parent = _root
	_root.add_child(bodies)
	await settle(world)

	print("tear_box")
	var made_count := [0]
	bodies.body_made.connect(func(_b: RigidBody3D, _f: VoxelFragment) -> void: made_count[0] += 1)
	world.build_box(Transform3D(Basis(), Vector3(10, 8, 10)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(world)
	var body := bodies.tear_box(Transform3D(Basis(), Vector3(10, 8, 10)), Vector3(0.6, 0.6, 0.6), 250)
	check(body != null and body is RigidBody3D, "tear_box returns a RigidBody3D")
	var frag: VoxelFragment = bodies.fragment_of(body) if body else null
	check(frag != null, "fragment_of(body) is non-null")
	check(frag != null and bodies.body_of(frag) == body, "body_of(fragment) returns the body")
	check(body != null and body.is_in_group(&"kept"), "body is in group kept")
	check(made_count[0] == 1, "body_made fired once (%d)" % made_count[0])
	if body:
		body.queue_free()
	await step(2)

	print("non-fragment")
	var sb := StaticBody3D.new()
	check(bodies.fragment_of(sb) == null, "fragment_of(StaticBody3D) is null")
	sb.free()

	print("split")
	world.build_box(Transform3D(Basis(), Vector3(20, 8, 20)), Vector3(1.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(world)
	var bar := bodies.tear_box(Transform3D(Basis(), Vector3(20, 8, 20)), Vector3(1.6, 0.6, 0.6), 250)
	bar.freeze = true
	var bar_frag := bodies.fragment_of(bar)
	bar_frag.dig_box(Transform3D(Basis(), bar.global_position), Vector3(0.4, 1.0, 1.0), 250, true)
	check(await until(5.0, func() -> bool: return bodies.all().size() == 2), "digging in two leaves two bodies (%d)" % bodies.all().size())
	var parts := bodies.all()
	check(parts.size() == 2 and bodies.fragment_of(parts[0]) != null and bodies.fragment_of(parts[1]) != null and bodies.fragment_of(parts[0]) != bodies.fragment_of(parts[1]),
		"each split body has its own fragment")
	for p in parts:
		p.queue_free()
	await step(2)

	print("spawn")
	var foam := bodies.spawn(Vector3(2, 6, 2), 0.8, Mat.FOAM)
	if foam:
		foam.freeze = true
	var foam_frag := bodies.fragment_of(foam) if foam else null
	check(foam != null and foam_frag != null and foam_frag.get_materials().has(Mat.FOAM), "spawn returns a foam body")
	check(world.get_density(Vector3(2, 6, 2)) == 0.0, "terrain density at spawn point is back to 0 (%.3f)" % world.get_density(Vector3(2, 6, 2)))
	if foam:
		foam.queue_free()
	await step(2)

	print("burn out")
	world.build_box(Transform3D(Basis(), Vector3(32, 8, 32)), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(world)
	var burn_body := bodies.tear_box(Transform3D(Basis(), Vector3(32, 8, 32)), Vector3(0.6, 0.6, 0.6), 250)
	burn_body.freeze = true
	var burn_ref: WeakRef = weakref(burn_body)
	var gone := [false]
	bodies.body_gone.connect(func(b: RigidBody3D) -> void:
		if b == burn_ref.get_ref():
			gone[0] = true)
	world.add_element_sphere(Vector3(32, 8, 32), 2.0, {"temperature": 900.0, "fire_strength": 1.0}, 45.0, 20.0)
	check(await until(45.0, func() -> bool: return gone[0] and burn_ref.get_ref() == null),
		"burning a timber piece out emits body_gone and frees the body")

	print("shatter on contact")
	world.build_box(Transform3D(Basis(), Vector3(48, 2, 48)), Vector3(4.0, 0.5, 4.0), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(48, 9, 48)), Vector3(0.5, 0.5, 0.5), Mat.GLASS, true)
	await settle(world)
	var glass := bodies.tear_box(Transform3D(Basis(), Vector3(48, 9, 48)), Vector3(0.6, 0.6, 0.6), 250)
	var glass_ref: WeakRef = weakref(glass)
	var glass_frag := bodies.fragment_of(glass)
	var start_vol := glass_frag.get_volume()
	var hit_impulse := [0.0]
	var hit_point := [Vector3.ZERO]
	bodies.touched.connect(func(b: RigidBody3D, _other: Node, point: Vector3, impulse: float) -> void:
		if b == glass_ref.get_ref() and impulse > hit_impulse[0]:
			hit_impulse[0] = impulse
			hit_point[0] = point)
	await until(4.0, func() -> bool:
		return hit_impulse[0] > 0.0 and (glass_ref.get_ref() == null or glass_frag.get_volume() < start_vol))
	check(hit_impulse[0] > 0.0, "dropping glass onto concrete emits touched with impulse > 0 (%.1f)" % hit_impulse[0])
	check(absf(hit_point[0].y - 2.5) < 0.8 and hit_point[0].distance_to(Vector3(48, 2.5, 48)) < 2.0,
		"touched point is in world space at the contact (%s)" % hit_point[0])
	check(glass_ref.get_ref() == null or glass_frag.get_volume() < start_vol,
		"and the glass shatters (%.2f -> %.2f)" % [start_vol, glass_frag.get_volume()])
	if glass_ref.get_ref() != null:
		(glass_ref.get_ref() as Node).queue_free()
	await step(2)

	print("resting weight does not shatter")
	var pad := StaticBody3D.new()
	var pad_cs := CollisionShape3D.new()
	var pad_box := BoxShape3D.new()
	pad_box.size = Vector3(8, 1, 8)
	pad_cs.shape = pad_box
	pad.add_child(pad_cs)
	pad.position = Vector3(36, 2, 48)
	_root.add_child(pad)
	world.build_box(Transform3D(Basis(), Vector3(36, 8, 48)), Vector3(0.5, 0.5, 0.5), Mat.GLASS, true)
	await settle(world)
	var gentle_glass := bodies.tear_box(Transform3D(Basis(), Vector3(36, 8, 48)), Vector3(0.6, 0.6, 0.6), 250)
	var gentle_ref: WeakRef = weakref(gentle_glass)
	var gentle_frag := bodies.fragment_of(gentle_glass)
	var gentle_vol := gentle_frag.get_volume()
	var gentle_imp := [0.0]
	bodies.touched.connect(func(b: RigidBody3D, _other: Node, _point: Vector3, impulse: float) -> void:
		if b == gentle_ref.get_ref() and impulse > gentle_imp[0]:
			gentle_imp[0] = impulse)
	var mesh_aabb := (gentle_glass.get_node("VoxelMesh") as MeshInstance3D).get_aabb()
	gentle_glass.global_position = Vector3(36, 2.5 - mesh_aabb.position.y + 0.01, 48)
	await rest([gentle_glass], 2.0)
	await settle(world)
	check(is_instance_valid(gentle_glass) and is_equal_approx(gentle_frag.get_volume(), gentle_vol),
		"resting glass does not shatter (%.2f -> %.2f, imp=%.1f)" % [gentle_vol, gentle_frag.get_volume(), gentle_imp[0]])
	if is_instance_valid(gentle_glass):
		gentle_glass.queue_free()
	pad.queue_free()
	await step(2)

	print("light contact debouncing")
	var light_pad := StaticBody3D.new()
	var light_cs := CollisionShape3D.new()
	var light_box := BoxShape3D.new()
	light_box.size = Vector3(8, 1, 8)
	light_cs.shape = light_box
	light_pad.add_child(light_cs)
	light_pad.position = Vector3(24, 2, 48)
	_root.add_child(light_pad)
	var light := bodies.spawn(Vector3(24, 8, 48), 0.6, Mat.FOAM)
	light.mass = 2.0
	light.can_sleep = false
	var light_ref: WeakRef = weakref(light)
	var light_imp := [0.0]
	var light_hits := [0]
	var counting := [false]
	var resting_hits := [0]
	bodies.touched.connect(func(b: RigidBody3D, _other: Node, _point: Vector3, impulse: float) -> void:
		if b == light_ref.get_ref():
			light_hits[0] += 1
			light_imp[0] = maxf(light_imp[0], impulse)
			if counting[0]:
				resting_hits[0] += 1)
	var light_aabb := (light.get_node("VoxelMesh") as MeshInstance3D).get_aabb()
	light.global_position = Vector3(24, 2.5 - light_aabb.position.y + 0.005, 48)
	await step(10)
	counting[0] = true
	await step(20)
	check(light_hits[0] > 0 and light_imp[0] < 1.0,
		"light resting contact is below 1 N*s (hits=%d, max=%.3f)" % [light_hits[0], light_imp[0]])
	check(resting_hits[0] == 0,
		"sub-1 N*s resting contact does not re-emit touched while resting (%d)" % resting_hits[0])
	if is_instance_valid(light):
		light.queue_free()
	light_pad.queue_free()
	await step(2)

	print("shatter terrain on contact")
	world.build_box(Transform3D(Basis(), Vector3(12, 2, 48)), Vector3(4.0, 0.5, 4.0), Mat.GLASS, true)
	world.build_box(Transform3D(Basis(), Vector3(12, 9, 48)), Vector3(0.5, 0.5, 0.5), Mat.STEEL, true)
	await settle(world)
	var steel := bodies.tear_box(Transform3D(Basis(), Vector3(12, 9, 48)), Vector3(0.6, 0.6, 0.6), 250)
	check(await until(4.0, func() -> bool: return world.get_density(Vector3(12, 2.2, 48)) < 0.5),
		"dropping steel onto glass terrain shatters the terrain")
	if is_instance_valid(steel):
		steel.queue_free()

	print("at the cap")
	for b in bodies.all():
		b.free()
	await step(2) # and those already going
	var me: Player = load("res://game/player/player.tscn").instantiate()
	me.is_local = false
	_root.add_child(me)
	me.global_position = Vector3(4, 10, 4)
	var retired: Array = []
	bodies.body_gone.connect(func(b: RigidBody3D) -> void: retired.append(b))
	var hold := func(b: RigidBody3D) -> RigidBody3D:
		if b:
			b.freeze = true
		return b
	for i in Bodies.MAX_BODIES - 2: # near the player, and the smallest there are
		hold.call(bodies.spawn(Vector3(2 + i % 8 * 1.5, 20, 2 + i / 8 * 1.5), 0.5, Mat.FOAM))
	var small: RigidBody3D = hold.call(bodies.spawn(Vector3(58, 20, 58), 0.6, Mat.FOAM)) # far off
	var big: RigidBody3D = hold.call(bodies.spawn(Vector3(58, 20, 50), 0.9, Mat.FOAM))
	check(bodies.all().size() == Bodies.MAX_BODIES, "%d bodies, the cap (%d)" % [Bodies.MAX_BODIES, bodies.all().size()])
	var next: RigidBody3D = hold.call(bodies.spawn(Vector3(20, 30, 20), 0.5, Mat.FOAM))
	check(next != null and retired == [small] and bodies.all().size() == Bodies.MAX_BODIES,
		"one more retires the smallest more than 40 m from every player, by the gone signal (%s)" % [retired])
	await step(1)
	check(not is_instance_valid(small), "and frees it")
	next = hold.call(bodies.spawn(Vector3(22, 30, 20), 0.5, Mat.FOAM))
	check(next != null and retired == [small, big], "then the next smallest far off")
	next = bodies.spawn(Vector3(24, 30, 20), 0.5, Mat.FOAM)
	check(next == null and retired.size() == 2 and bodies.all().size() == Bodies.MAX_BODIES, "with none far off, it refuses")
	me.queue_free()
