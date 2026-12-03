# tests/run.sh items
# Scavenging: the tear tool, the bucket, the backpack, and what each seed lays out to find.
extends TestLib

var c: CityWorld


func _run() -> void:
	print("tear tool")
	check(is_equal_approx(TearTool.pull_seconds(Mat.TIMBER), 0.3), "timber pulls in 0.3 s")
	check(is_equal_approx(TearTool.pull_seconds(Mat.CONCRETE), 1.0), "concrete in 1 s")
	check(is_equal_approx(TearTool.pull_seconds(Mat.STEEL), 2.0), "steel in 2 s")
	check(is_equal_approx(TearTool.pull_seconds(Mat.FOAM), 0.3), "foam (hardness 0) as the softest")
	check(TearTool.pull_seconds(Mat.FOUNDATION) < 0.0, "the foundation cannot be pulled")
	c = await city()
	var p := player(c, Vector3(0, 2.1, 3))
	await wait(0.5)
	c.world.build_box(Transform3D(Basis(), Vector3(4, 3, -4)), Vector3(1.5, 1, 1.5), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-4, 3, -4)), Vector3(1.5, 1, 1.5), Mat.STEEL, true)
	await settle(c.world)
	var slab := p.tear_tool.pull(Vector3(4, 4, -4), Vector3.UP, true)
	check(slab != null and slab.mass > 500.0, "a timber slab comes away as a part (%.0f kg)" % (slab.mass if slab else 0.0))
	var ball := p.tear_tool.pull(Vector3(-4, 4, -4), Vector3.UP, false)
	check(ball != null and c.bridge.fragment_of(ball).get_materials().has(Mat.STEEL), "a ball of steel too")
	if ball:
		var was := ball.global_position
		ball.gravity_scale = 0.0
		for i in 60:
			ball.linear_velocity = Vector3.UP * 0.5
			await physics_frame
		check(ball.global_position.y > was.y + 0.3, "the ball lifts out of its hole (%.2f m)" % (ball.global_position.y - was.y))
	check(p.tear_tool.pull(Vector3(0, 2, -6), Vector3.UP, true) == null, "the foundation gives nothing")
	await wait(0.5)
	var before: float = c.bridge.fragment_of(slab).get_volume()
	check(p.tear_tool.pull(slab.global_position + Vector3.UP * 0.25, Vector3.UP, true) == null, "on a loose part it cuts, making nothing new itself")
	await wait(0.5)
	check(not is_instance_valid(slab) or c.bridge.fragment_of(slab) == null or c.bridge.fragment_of(slab).get_volume() < before, "cuts into it")

	print("backpack")
	var pack := p.backpack
	check(pack.slots.size() == 2, "two slots")
	c.world.build_box(Transform3D(Basis(), Vector3(4, 3, 4)), Vector3(1, 1, 1), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-4, 3, 4)), Vector3(1, 1, 1), Mat.TIMBER, true)
	await settle(c.world)
	var small := c.bridge.tear_box(Transform3D(Basis(), Vector3(4, 3, 4)), Vector3(0.35, 0.35, 0.35), 250)
	var big := c.bridge.tear_box(Transform3D(Basis(), Vector3(-4, 3, 4)), Vector3(0.5, 0.5, 0.5), 250)
	await wait(0.3)
	check(Backpack.pocketable(c, small), "the smallest piece pockets (%.2f m3)" % c.bridge.fragment_of(small).get_volume())
	check(not Backpack.pocketable(c, big), "a 1.8 m3 one does not (%.2f m3)" % c.bridge.fragment_of(big).get_volume())
	var fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	c.parts.add_child(fan)
	var dev: TkDevice = DeviceTable.device(fan)
	dev.wear = 12.5
	check(pack.add(fan) and not fan.is_inside_tree(), "a device pockets, out of the world")
	check(pack.add(small), "a small piece too")
	var third: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
	c.parts.add_child(third)
	check(not pack.add(third), "a third item on two slots is refused")
	var out := pack.take(0)
	check(out == fan and fan.is_inside_tree() and is_equal_approx(dev.wear, 12.5), "taken out again, with its wear")
	pack.add(fan)
	var more: Array[RigidBody3D] = []
	for n: StringName in [&"cannon", &"rocket", &"chiller"]:
		var d: RigidBody3D = DeviceTable.scene(n).instantiate()
		c.parts.add_child(d)
		more.append(d)
	check(pack.set_pack(true).is_empty() and pack.slots.size() == 5, "the backpack: five slots")
	for d in more:
		pack.add(d)
	check(pack.count() == 5, "five items")
	var dropped := pack.set_pack(false)
	check(dropped.size() == 3 and pack.count() == 2 and pack.slots.size() == 2, "losing it drops three, keeps two")
	check(dropped.all(func(n: Node3D) -> bool: return n.is_inside_tree()), "dropped into the world")
	var all := pack.drop_all(Vector3(0, 3, 3))
	check(all.size() == 2 and pack.count() == 0, "drop_all empties every slot")
	check(pack.drop_all(Vector3(0, 3, 3)).is_empty(), "and again drops nothing")

	print("bucket")
	var bucket: Bucket = load("res://game/items/bucket.tscn").instantiate()
	c.parts.add_child(bucket)
	check(not bucket.full, "empty")
	bucket.global_position = Vector3(12, -0.5, 0)
	check(bucket.fill(c), "fills from the flood")
	var wood := Vector3(-4, 2.6, -1)
	c.world.build_box(Transform3D(Basis(), wood), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(c.world)
	var burner := c.bridge.tear_box(Transform3D(Basis(), wood), Vector3(0.5, 0.5, 0.5), 250)
	var f := c.bridge.fragment_of(burner)
	c.world.add_element_sphere(burner.global_position, 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 1.0)
	check(await until(5.0, func() -> bool: return f.is_burning()), "a timber part burns")
	bucket.splash(c, burner.global_position)
	check(not bucket.full, "the splash empties it")
	check(await until(3.0, func() -> bool: return not f.is_burning()), "and puts it out")

	print("interact")
	var balloon: RigidBody3D = DeviceTable.scene(&"balloon").instantiate()
	balloon.freeze = true # where it is put is where it stays while it is switched
	c.parts.add_child(balloon)
	var cam := p.camera
	balloon.global_position = cam.global_position - cam.global_basis.z * 2.0
	await wait(0.2)
	var balloon_dev: TkDevice = DeviceTable.device(balloon)
	check(not balloon_dev.active, "a device found in a crate waits for a switch")
	p.backpack.interact()
	check(balloon_dev.active, "X switches on what is under the crosshair")
	p.backpack.interact()
	check(not balloon_dev.active, "and X again switches it off")

	print("loot")
	for s in [1, 2, 3, 4, 5]:
		var g := CityTerrainGenerator.new()
		g.seed = s
		var plan := Loot.deal(g)
		var counts := {}
		for e: Dictionary in plan:
			counts[e.what] = counts.get(e.what, 0) + 1
		check(DeviceTable.NAMES.all(func(n: StringName) -> bool: return counts.get(n, 0) >= 2), "seed %d: every device at least twice" % s)
		check(counts.get(&"backpack", 0) == 1, "seed %d: one backpack" % s)
		check(counts.get(&"drum", 0) >= 6, "seed %d: fuel drums (%d)" % [s, counts.get(&"drum", 0)])
		check(counts.get(&"slab", 0) >= 6, "seed %d: hanging slabs (%d)" % [s, counts.get(&"slab", 0)])
	var loot: Loot = load("res://game/world/loot.gd").new()
	loot.city = c
	c.add_child(loot)
	await wait(1.0)
	var near := get_nodes_in_group(&"loot").filter(func(n: Node3D) -> bool: return n.global_position.length() < 200.0)
	check(loot.spawned > 0 or near.is_empty(), "loot appears as its ground loads (%d)" % loot.spawned)
	check(loot.pending() + loot.spawned == loot.plan.size(), "the rest waits for its ground")
