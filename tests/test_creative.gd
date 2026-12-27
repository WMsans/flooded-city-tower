# tests/run.sh creative
# The debug creative mode on a small world: it finds its own world and bodies, digs and builds terrain, digs a
# torn-off part, and as the sprayer's sandbox fills the tank with any state, and sets the weather. Its UI is its
# own scene; no game node knows it exists.
extends TestLib


func _run() -> void:
	var w := await small_world()
	var cam := Camera3D.new()
	cam.position = Vector3(8, 20, 8)
	_root.add_child(cam)
	var mode: CreativeMode = load("res://game/debug/creative.tscn").instantiate()
	_root.add_child(mode)
	await step(2)
	var world: VoxelWorld = w.world
	check(mode.world == world and mode.bodies == w.bodies, "finds the world and bodies on its own")
	check(mode.ui.button_count() == world.material_set.materials.size(), "the palette has every material (%d)" % world.material_set.materials.size())
	check(not mode.on, "starts off")

	print("pickup beacons")
	var pickups := Pickups.new()
	pickups.plan = [
		{"what": &"relic", "value": &"deep_tank", "at": Vector3(10, 5, 10)},
		{"what": &"relic", "value": &"intake", "at": Vector3(20, 6, 20)},
	]
	pickups._waiting.assign([0, 1])
	_root.add_child(pickups)
	mode.pickups = pickups
	var beams: Node3D = mode.get_node("Beacons")
	check(beams.get_child_count() == 0, "no pickup beacons while creative is off")
	mode.set_on(true)
	await step(1)
	check(beams.get_child_count() == 2, "creative shows a beacon over each waiting pickup (%d)" % beams.get_child_count())
	var first: MeshInstance3D = null
	for b: MeshInstance3D in beams.get_children():
		if b.global_position.x == 10.0 and b.global_position.z == 10.0:
			first = b
	check(first != null, "one beacon stands on the pickup's spot")
	if first != null:
		var cyl := first.mesh as CylinderMesh
		var mat := first.material_override as StandardMaterial3D
		var tier_color: Color = Relics.TIER_COLOR[Relics.make(&"deep_tank").tier()]
		check(cyl != null and cyl.height >= 100.0 and first.global_position.y > 105.0,
			"and rises high into the sky like a beacon (h=%.1f y=%.1f)" % [cyl.height if cyl else 0.0, first.global_position.y])
		check(mat != null and mat.no_depth_test and mat.emission.is_equal_approx(tier_color),
			"in the relic's tier colour, drawn through terrain")
	pickups._waiting.erase(0)
	pickups._spawn(pickups.plan[0])
	await step(1)
	check(beams.get_child_count() == 2, "a spawned pickup keeps its beacon (pending + spawned = 2)")
	var spawned := pickups.get_child(0) as Pickup
	spawned.global_position = Vector3(12, 9, 10)
	await step(1)
	var followed := beams.get_children().any(func(b: MeshInstance3D) -> bool:
		return is_equal_approx(b.global_position.x, 12.0) and is_equal_approx(b.global_position.z, 10.0))
	check(followed, "and the beacon follows the pickup when it moves")
	spawned.queue_free()
	await step(2)
	check(beams.get_child_count() == 1, "a taken pickup's beacon goes away")
	mode.set_on(false)
	await step(1)
	check(beams.get_child_count() == 0, "turning creative off clears the beacons")
	pickups.queue_free()
	await step(2)

	world.build_box(Transform3D(Basis(), Vector3(8, 4, 8)), Vector3(3, 3, 3), Mat.CONCRETE, true)
	await settle(world)
	check(world.get_density(Vector3(8, 6.5, 8)) > 0.0, "a concrete block to work on")
	check(mode.dig_ray(Vector3(8, 14, 8), Vector3.DOWN), "the aim finds the block")
	check(world.get_density(Vector3(8, 6.5, 8)) < 0.01, "and digs a hole in it")
	check(world.get_density(Vector3(8, 3, 8)) > 0.0, "the rest stays")
	mode.set_material(Mat.STEEL)
	check(mode.place_ray(Vector3(8, 14, 8), Vector3.DOWN), "the aim finds the hole's floor")
	var hit := world.raycast(Vector3(8, 14, 8), Vector3.DOWN, 20.0)
	check(int(hit.get("material", -1)) == Mat.STEEL, "and builds the chosen material (%s)" % hit.get("material", -1))

	print("parts")
	var at := Vector3(24, 20, 8)
	world.build_box(Transform3D(Basis(), at), Vector3(2, 1, 2), Mat.TIMBER, true)
	await settle(world)
	var part: RigidBody3D = w.bodies.tear_box(Transform3D(Basis(), at), Vector3(1, 1, 1), 250)
	check(part != null, "a timber part")
	if part == null:
		return
	part.global_position = Vector3(40, 24, 40) # clear of the terrain it came out of
	part.freeze = true
	await settle(world)
	var f: VoxelFragment = w.bodies.fragment_of(part)
	check(f != null, "with its voxels")
	var volume: float = f.get_volume()
	var from := part.global_position + Vector3(0, 8, 0)
	check(not mode.place_ray(from, Vector3.DOWN), "place refuses a part")
	check(mode.dig_ray(from, Vector3.DOWN), "the aim finds the part")
	await step(2)
	check(f.get_volume() < volume, "and carves it (%.2f -> %.2f m³)" % [volume, f.get_volume()])

	print("settings")
	mode.set_brush(0.1)
	check(is_equal_approx(mode.brush, CreativeMode.MIN_BRUSH), "the brush stops at its smallest")
	mode.set_brush(9.0)
	check(is_equal_approx(mode.brush, CreativeMode.MAX_BRUSH), "and its largest")
	mode.set_material(Mat.TIMBER)
	check(mode.material == Mat.TIMBER, "a material can be chosen")
	mode.ui.material_chosen.emit(Mat.ICE)
	check(mode.material == Mat.ICE, "and the palette's signal reaches the mode")

	print("sprayer sandbox")
	check(not mode.grant(), "without a player there is no tank to fill")
	var p: Player = load("res://game/player/player.tscn").instantiate()
	p.is_local = false
	p.position = Vector3(56, 20, 56)
	_root.add_child(p)
	mode.player = p
	var tank := p.sprayer.tank
	mode.set_material(Mat.SAND)
	mode.set_state("Red hot", true)
	mode.set_state("Wet", true)
	mode.set_state("Wet", false)
	check(mode.grant(), "fills the tank")
	check(tank.amount_of(Mat.SAND) == tank.capacity and tank.total() == tank.capacity, "with the chosen material, full (%d)" % tank.total())
	check(is_equal_approx(tank.state_of(Mat.SAND).temperature, 900.0) and is_zero_approx(tank.state_of(Mat.SAND).wetness), "in the chosen state only (%s)" % tank.state_of(Mat.SAND))
	mode.set_state("Red hot", false)
	mode.set_material(Mat.STEEL)
	press(mode, "Fill tank")
	check(tank.amount_of(Mat.STEEL) == tank.capacity and tank.total() == tank.capacity, "a full tank is refilled with another material")
	check(is_equal_approx(tank.state_of(Mat.STEEL).temperature, 20.0), "at rest with no state chosen (%s)" % tank.state_of(Mat.STEEL))
	press(mode, "Charged")
	press(mode, "Fill tank")
	check(is_equal_approx(tank.state_of(Mat.STEEL).charge, 1.0), "the state toggles reach the tank")

	print("relics")
	var titles := Relics.ids().map(func(id: StringName) -> String: return Relics.make(id).title())
	var buttons := mode.ui.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	check(titles.all(func(t: String) -> bool: return buttons.has(t)) and buttons.has("+10 Deep Tank"),
		"a button for each of the %d relics and for +10 Deep Tank" % titles.size())
	mode.grant_relic(&"deep_tank", 3)
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 3, "grant_relic gives its stacks")
	mode.grant_relic(&"no_such_relic", 2)
	check(p.sprayer.relics.items.size() == 1, "an unknown relic changes nothing")
	press(mode, "+10 Deep Tank")
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 13, "the button gives ten more")
	mode.player = null
	mode.grant_relic(&"deep_tank")
	mode.player = p

	print("weather")
	check(not mode.set_front(&"surge", true), "no weather in this scene to set")
	var sky := Weather.new()
	mode.weather = sky
	press(mode, "Surge")
	press(mode, "Fog")
	check(sky.tonight.has(&"surge") and sky.tonight.has(&"fog"), "tonight's fronts are picked (%s)" % [sky.tonight])
	press(mode, "Surge")
	check(sky.tonight.size() == 1 and sky.tonight[0] == &"fog", "and unpicked (%s)" % [sky.tonight])
	sky._cone.free() # never in the tree, so never adopted
	sky.free()

	print("time scrub")
	check(mode.clock == null and not mode.step_time(30.0), "without a RunClock, creative stays clean and step_time returns false")
	var clock := RunClock.new()
	clock.durations = {RunClock.DAY: 100.0, RunClock.DUSK: 40.0, RunClock.NIGHT: 80.0}
	_root.add_child(clock)
	clock.start()
	mode.clock = clock
	check(mode.step_time(60.0), "step_time advances when a RunClock is wired")
	check(clock.phase == RunClock.DAY and is_equal_approx(clock.phase_progress(), 0.6),
		"clock moved to DAY 60%% (phase=%d p=%.2f)" % [clock.phase, clock.phase_progress()])
	check(mode.ui.get_node("Readout").text.contains("DAY 60%"), "readout displays current phase and progress (%s)" % mode.ui.get_node("Readout").text)
	mode.step_time(60.0) # 60 + 60 = 120 -> DUSK 0.5
	check(clock.phase == RunClock.DUSK and is_equal_approx(clock.phase_progress(), 0.5),
		"step_time crosses into DUSK 50%% (phase=%d p=%.2f)" % [clock.phase, clock.phase_progress()])
	mode.step_time(-500.0)
	check(clock.phase == RunClock.DAY and is_equal_approx(clock.phase_progress(), 0.0),
		"step_time clamps backward at DAY 0%%")
	clock.queue_free()


## Presses the palette's button of that text, as a click would.
func press(mode: CreativeMode, text: String) -> void:
	for b: Button in mode.ui.find_children("*", "Button", true, false):
		if b.text == text:
			if b.toggle_mode:
				b.button_pressed = not b.button_pressed
			else:
				b.pressed.emit()
			return
	check(false, "a '%s' button" % text)
