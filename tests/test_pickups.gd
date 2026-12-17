# tests/run.sh pickups
# Upgrade pickups: where a seed deals them, what taking one does, and that they appear as their ground loads.
extends TestLib

## metres from the start each island upgrade lies within over seeds 1..20: [median, worst]
const EARLY := {&"chamber": [250.0, 550.0], &"pressure": [290.0, 600.0], &"nozzle": [470.0, 600.0]}

var c: CityWorld


## A pickup of `what` standing `off` from the middle of `p`'s body.
func _put(p: Player, what: StringName, value: Variant, off := Vector3(0, 0, -1)) -> Pickup:
	c.pickups._spawn({"what": what, "value": value, "at": p.global_position + Vector3.UP * Player.CHEST + off})
	return c.pickups.get_child(-1) as Pickup


func _run() -> void:
	print("the deal")
	var g := CityTerrainGenerator.new()
	var missing: Array[String] = []
	var misplaced: Array[String] = []
	var early := {&"chamber": [], &"pressure": [], &"nozzle": []} # the island ones' distances from the start
	var jets := 0
	for s in range(1, 21):
		g.seed = s
		var plan := Pickups.deal(g)
		var high := g.get_spawn_points(&"crate_high") # floating islands and spires only
		var have := plan.map(func(e: Dictionary) -> String: return "%s %s" % [e.what, e.value])
		for want: String in ["nozzle wide_coat", "nozzle mortar", "nozzle jet", "pressure 2", "pressure 3", "pressure 4", "pressure 5"]:
			if not have.has(want):
				missing.append("seed %d %s" % [s, want])
		if have.count("chamber <null>") < 2:
			missing.append("seed %d chambers" % s)
		var spots := {}
		for e in plan:
			spots[e.at] = true
			if e.what == &"pressure" and e.value == 5 and not high.has(e.at):
				misplaced.append("seed %d %s" % [s, e.at])
		if spots.size() != plan.size():
			misplaced.append("seed %d two on one spot" % s)
		var start := Start.find(g)
		for e in plan.slice(0, 3): # the island row is dealt first
			early[e.what].append(Vector2(e.at.x - start.x, e.at.z - start.z).length())
		jets += int(have.count("nozzle jet") > 1)
	check(missing.is_empty(), "seeds 1..20 all deal 3 nozzles, 2 chambers and pressures 2-5 (%s missing)" % [missing])
	check(misplaced.is_empty(), "pressure 5 only on a floating island or a spire, one pickup a spot (%s)" % [misplaced])
	for what: StringName in EARLY:
		var d: Array = early[what]
		d.sort()
		check(d.size() == 20 and d[10] <= EARLY[what][0] and d[-1] <= EARLY[what][1],
			"the island %s lies near the start (median %.0f m, max %.0f m)" % [what, d[10], d[-1]])
	check(jets < 20, "not every seed has a second jet (%d do)" % jets)
	g.seed = 7
	check(Pickups.deal(g) == Pickups.deal(g), "one seed, one deal")

	c = await city()
	check(c.pickups.plan == Pickups.deal(c.generator) and c.pickups.pending() == c.pickups.plan.size(),
		"the city lays out its seed's pickups")

	print("taking")
	var p := player(c, Vector3(0, 2.1, 2))
	await step(3)
	var five := _put(p, &"pressure", 5)
	check(p.sprayer.pressure == 1, "pressure starts at 1")
	five.take(p)
	check(p.sprayer.pressure == 5 and five.is_queued_for_deletion(), "a pressure-5 pickup at pressure 1 gives 5, and goes")
	_put(p, &"pressure", 3).take(p)
	check(p.sprayer.pressure == 5, "a lower tier takes nothing away")
	_put(p, &"chamber", null).take(p)
	_put(p, &"chamber", null).take(p)
	check(p.sprayer.chambers.size() == 3, "the third chamber makes 3")
	_put(p, &"chamber", null).take(p)
	check(p.sprayer.chambers.size() == 3, "a fourth does nothing")
	_put(p, &"nozzle", &"mortar").take(p)
	check(p.sprayer.nozzles.has(&"mortar"), "a nozzle pickup adds its nozzle")

	print("interact")
	await step(2)
	var far := _put(p, &"nozzle", &"jet", Vector3(0, 0, -2.5))
	p.interact()
	check(not far.is_queued_for_deletion() and not p.sprayer.nozzles.has(&"jet"), "nothing beyond 2 m is taken")
	var near := _put(p, &"nozzle", &"wide_coat", Vector3(0, 0, 1))
	var farther := _put(p, &"nozzle", &"jet", Vector3(0, 0, -1.6))
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	p._handle_sprayer_input(e)
	check(near.is_queued_for_deletion() and p.sprayer.nozzles.has(&"wide_coat") and not farther.is_queued_for_deletion(),
		"interact takes the nearest within 2 m, one at a time")

	print("looks")
	var shapes := {}
	var colours := {}
	for what: StringName in [&"chamber", &"pressure", &"nozzle"]:
		for m: MeshInstance3D in _put(p, what, 2 if what == &"pressure" else &"jet").find_children("*", "MeshInstance3D", true, false):
			shapes[what] = m.mesh.get_class() + str(m.mesh.get_aabb().size)
			colours[(m.material_override as StandardMaterial3D).albedo_color] = what
	check(shapes.size() == 3 and colours.size() == 3, "each kind can be seen, in a shape and colour of its own")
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
