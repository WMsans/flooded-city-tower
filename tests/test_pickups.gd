# tests/run.sh pickups
# Relic pickups: where a seed deals them, what taking one does, and that they appear as their ground loads.
extends TestLib

var c: CityWorld


## A pickup of `what` standing `off` from the middle of `p`'s body.
func _put(p: Player, what: StringName, value: Variant, off := Vector3(0, 0, -1)) -> Pickup:
	c.pickups._spawn({"what": what, "value": value, "at": p.global_position + Vector3.UP * Player.CHEST + off})
	return c.pickups.get_child(-1) as Pickup


func _run() -> void:
	print("the deal")
	var g := CityTerrainGenerator.new()
	var bad: Array[String] = []
	var sizes: Array[int] = []
	for s in range(1, 21):
		g.seed = s
		var plan := Pickups.deal(g)
		sizes.append(plan.size())
		var ids := plan.map(func(e: Dictionary) -> StringName: return e.value)
		if not plan.all(func(e: Dictionary) -> bool: return e.what == &"relic" and Relics.ids().has(e.value)):
			bad.append("seed %d: an entry is not a known relic" % s)
		if ids.count(&"intake") < 4:
			bad.append("seed %d: %d intakes" % [s, ids.count(&"intake")])
		if plan.size() > 30:
			bad.append("seed %d: %d relics" % [s, plan.size()])
		var spots := {}
		for e in plan:
			spots[(e.at as Vector3).snapped(Vector3(2, 2, 2))] = spots.get((e.at as Vector3).snapped(Vector3(2, 2, 2)), 0) + 1
		if spots.values().any(func(n: int) -> bool: return n > 3):
			bad.append("seed %d: more than 3 on a spot" % s)
	check(bad.is_empty(), "seeds 1..20: known relics, 4 intakes or more, at most 30, at most 3 a spot (%s)" % [bad])
	check(sizes.min() >= 8, "every seed deals at least 8 relics (%s)" % [sizes])
	g.seed = 7
	check(Pickups.deal(g) == Pickups.deal(g), "one seed, one deal")
	var other := CityTerrainGenerator.new()
	other.seed = 8
	check(Pickups.deal(g) != Pickups.deal(other), "another seed, another deal")

	c = await city()
	check(c.pickups.plan == Pickups.deal(c.generator) and c.pickups.pending() == c.pickups.plan.size(),
		"the city lays out its seed's pickups")

	print("taking")
	var p := player(c, Vector3(0, 2.1, 2))
	await step(3)
	var tank := _put(p, &"relic", &"deep_tank")
	tank.take(p)
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 1 and tank.is_queued_for_deletion(), "a relic pickup gives the relic, and goes")
	_put(p, &"relic", &"deep_tank").take(p)
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 2 and p.sprayer.relics.items.size() == 1, "the same relic again is a second stack, not a second relic")
	p.sprayer.relics.reset()
	check(p.sprayer.relics.items.is_empty(), "a restart leaves none")

	print("interact")
	await step(2)
	var far := _put(p, &"relic", &"jet", Vector3(0, 0, -2.5))
	p.interact()
	check(not far.is_queued_for_deletion() and p.sprayer.relics.stacks_of(&"jet") == 0, "nothing beyond 2 m is taken")
	var near := _put(p, &"relic", &"wide_coat", Vector3(0, 0, 1))
	var farther := _put(p, &"relic", &"jet", Vector3(0, 0, -1.6))
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	p._handle_sprayer_input(e)
	check(near.is_queued_for_deletion() and p.sprayer.relics.stacks_of(&"wide_coat") == 1 and not farther.is_queued_for_deletion(),
		"interact takes the nearest within 2 m, one at a time")

	print("looks")
	var colours := {}
	for id: StringName in [&"deep_tank", &"intake", &"jet"]:
		for m: MeshInstance3D in _put(p, &"relic", id).find_children("*", "MeshInstance3D", true, false):
			colours[(m.material_override as StandardMaterial3D).albedo_color] = id
	check(colours.size() == 3, "each relic can be seen in a colour of its own")
	for n in c.pickups.get_children():
		n.free()

	print("pickups appear as their ground loads")
	var at := Vector3.ZERO
	for entry in c.pickups.plan:
		if (entry.at as Vector3).length() > at.length():
			at = entry.at
	var waiting := c.pickups.pending()
	p.active = false
	p.set_physics_process(false)
	p.get_node(^"Viewer").free()
	p.global_position = at + Vector3.UP
	await wait(1.5)
	check(c.pickups.get_child_count() == 0 and c.pickups.pending() == waiting, "none before the ground is there")
	var viewer := VoxelViewer.new()
	viewer.view_distance = 64.0
	viewer.position = at
	_root.add_child(viewer)
	check(await until(120.0, func() -> bool: return c.pickups.get_child_count() > 0), "one appears at %s" % [at])
	check(c.pickups.pending() < waiting and c.world.is_area_ready(AABB(at - Vector3(2, 2, 2), Vector3(4, 4, 4)), true),
		"off the waiting list, on ground with collision")
