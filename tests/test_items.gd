# tests/run.sh items
# Scavenging: the tear tool, the bucket, the unified inventory, and what each seed lays out to find.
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

	print("inventory")
	var inv := p.inventory
	check(inv != null, "player has inventory")
	check(inv.hand_slots.size() == 2 and inv.pack_slots.size() == 4, "2 hand slots and 4 pack slots")
	check(Inventory.POUCH_CAPACITY == 120, "pouch capacity is 120")
	c.world.build_box(Transform3D(Basis(), Vector3(4, 3, 4)), Vector3(1, 1, 1), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-4, 3, 4)), Vector3(1, 1, 1), Mat.TIMBER, true)
	await settle(c.world)
	var small := c.bridge.tear_box(Transform3D(Basis(), Vector3(4, 3, 4)), Vector3(0.35, 0.35, 0.35), 250)
	var big := c.bridge.tear_box(Transform3D(Basis(), Vector3(-4, 3, 4)), Vector3(0.5, 0.5, 0.5), 250)
	await wait(0.3)
	check(Inventory.pocketable(c, small), "the smallest piece pockets (%.2f m3)" % c.bridge.fragment_of(small).get_volume())
	check(not Inventory.pocketable(c, big), "a 1.8 m3 one does not (%.2f m3)" % c.bridge.fragment_of(big).get_volume())
	var fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	c.parts.add_child(fan)
	var dev: TkDevice = DeviceTable.device(fan)
	dev.wear = 12.5
	check(inv.stow_item(fan, &"hand", 0) and not fan.is_inside_tree(), "a device stows in hand[0], out of the world")
	check(inv.stow_item(small, &"hand", -1), "a small piece stows in free hand[1]")
	var third: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
	c.parts.add_child(third)
	check(not inv.stow_item(third, &"hand", -1), "a third item on two hand slots is refused")
	check(inv.move_item(&"hand", 0, &"pack", 2) and inv.hand_slots[0] == null and inv.pack_slots[2] == fan, "moves from hand[0] to pack[2]")
	var out := inv.take_slot(&"pack", 2)
	check(out == fan and fan.is_inside_tree() and is_equal_approx(dev.wear, 12.5) and inv.pack_slots[2] == null, "taken out again from pack[2], with its wear")
	inv.select_hand(1)
	check(inv.active_hand == 1, "select_hand switches active hand")
	check(inv.stow_item(fan, &"hand", 0) and inv.stow_item(third, &"pack", 0), "stows items into hand and pack")

	print("pouch")
	check(inv.add_piece(Mat.CONCRETE, 100) == 100, "adds 100 concrete pieces")
	check(inv.add_piece(Mat.TIMBER, 30) == 20, "caps timber add at 120 pouch capacity")
	check(inv.pouch_total() == 120, "pouch total is 120")
	check(inv.add_piece(Mat.ROCK, 1) == 0 and inv.pouch_total() == 120, "overflow add returns 0")
	check(inv.selected_material == Mat.CONCRETE, "initial selected material is concrete")
	check(inv.cycle_material(1) == Mat.TIMBER, "cycle_material(1) selects timber")
	check(inv.consume_piece() == Mat.TIMBER and inv.pouch.get(Mat.TIMBER, 0) == 19, "consume_piece decrements timber")
	for i in 19:
		inv.consume_piece()
	check(inv.pouch.get(Mat.TIMBER, 0) == 0 and inv.selected_material == Mat.CONCRETE, "depleting timber auto-advances to concrete")

	var debris_before := c.debris.piece_count()
	var dropped := inv.drop_all(Vector3(0, 3, 3))
	check(dropped.size() == 3 and inv.hand_slots.all(func(s: Variant) -> bool: return s == null) and inv.pack_slots.all(func(s: Variant) -> bool: return s == null), "drop_all drops all hand and pack items (%d)" % dropped.size())
	check(dropped.all(func(n: Node3D) -> bool: return n.is_inside_tree()), "dropped items are in the world")
	check(inv.pouch_total() == 0 and inv.selected_material == -1, "drop_all empties pouch")
	check(c.debris.piece_count() > debris_before and c.debris.piece_count() <= debris_before + 24, "drop_all bursts up to 24 debris pieces (%d)" % (c.debris.piece_count() - debris_before))
	check(inv.drop_all(Vector3(0, 3, 3)).is_empty(), "drop_all again drops nothing")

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
	p.inventory.interact()
	check(balloon_dev.active, "X switches on what is under the crosshair")
	p.inventory.interact()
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
		check(counts.get(&"backpack", 0) == 0, "seed %d: zero backpack loot" % s)
		check(counts.get(&"drum", 0) >= 6, "seed %d: fuel drums (%d)" % [s, counts.get(&"drum", 0)])
		check(counts.get(&"slab", 0) >= 6, "seed %d: hanging slabs (%d)" % [s, counts.get(&"slab", 0)])
	var loot: Loot = load("res://game/world/loot.gd").new()
	loot.city = c
	c.add_child(loot)
	await wait(1.0)
	var near := get_nodes_in_group(&"loot").filter(func(n: Node3D) -> bool: return n.global_position.length() < 200.0)
	check(loot.spawned > 0 or near.is_empty(), "loot appears as its ground loads (%d)" % loot.spawned)
	check(loot.pending() + loot.spawned == loot.plan.size(), "the rest waits for its ground")

	print("anchored crates")
	var e := {"what": &"fan", "at": Vector3(-6, 3.0, 6)} # a standing spot: about a metre above the foundation (top 2)
	loot._spawn(e)
	var cr: RigidBody3D = get_nodes_in_group(&"loot").filter(func(n: Node3D) -> bool: return Vector2(n.global_position.x, n.global_position.z).distance_to(Vector2(-6, 6)) < 0.1)[0]
	await step(30)
	check(c.bonds.is_anchored(cr) and absf(cr.global_position.y - 2.45) < 0.15, "a spawned crate is anchored resting on the ground below its spot (y %.2f)" % cr.global_position.y)
	var ram := box(cr.global_position + Vector3(0, 0.2, 3), 60.0, Vector3.ONE * 0.6) # clear of the floor: a crate would burst on it
	ram.gravity_scale = 0.0
	ram.linear_velocity = Vector3(0, 0, -15)
	var cr_id := cr.get_instance_id()
	check(await until(2.0, func() -> bool: return not is_instance_id_valid(cr_id) or (instance_from_id(cr_id) as Node).is_queued_for_deletion()), "a hard blow still bursts an anchored crate")

	loot._spawn({"what": &"fan", "at": Vector3(6, 3.0, 6)})
	var cr2: RigidBody3D = get_nodes_in_group(&"loot").filter(func(n: Node3D) -> bool: return Vector2(n.global_position.x, n.global_position.z).distance_to(Vector2(6, 6)) < 0.1)[0]
	await step(5)
	var shard := box(cr2.global_position + Vector3(0, 0, 3), 5.0, Vector3.ONE * 0.4)
	shard.collision_layer = TerrainDebris.DEBRIS_LAYER
	shard.collision_mask = 1 | TerrainDebris.DEBRIS_LAYER
	shard.gravity_scale = 0.0
	shard.linear_velocity = Vector3(0, 0, -15)
	var cr2_id := cr2.get_instance_id()
	check(await until(2.0, func() -> bool: return not is_instance_id_valid(cr2_id) or (instance_from_id(cr2_id) as Node).is_queued_for_deletion()), "flying debris bursts a crate too")
