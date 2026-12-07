# tests/run.sh creative
# The debug creative mode on a small world: it finds its own world and bridge, digs and builds terrain, and digs a
# torn-off part. Its UI is its own scene; no game node knows it exists.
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
	check(mode.world == world and mode.bridge == w.bridge, "finds the world and the bridge on its own")
	check(mode.ui.button_count() == world.material_set.materials.size(), "the palette has every material (%d)" % world.material_set.materials.size())
	check(not mode.on, "starts off")

	print("terrain")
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
	var part: RigidBody3D = w.bridge.tear_box(Transform3D(Basis(), at), Vector3(1, 1, 1), 250)
	check(part != null, "a timber part")
	if part == null:
		return
	part.global_position = Vector3(40, 24, 40) # clear of the terrain it came out of
	w.bonds.set_anchored(part, true)
	await settle(world)
	var f: VoxelFragment = w.bridge.fragment_of(part)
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

	print("items")
	check(mode.ui.item_count() == CreativeMode.items().size() and CreativeMode.items().has(&"hover_plate"),
		"an item for each thing that can be spawned (%d)" % CreativeMode.items().size())
	mode.ui.item_chosen.emit(&"time_bomb")
	check(mode.item == &"time_bomb", "an item can be chosen")
	check(mode.place_ray(Vector3(8, 14, 8), Vector3.DOWN), "and RMB spawns it where the aim meets the ground")
	var bombs: Array = _root.get_children().filter(func(n: Node) -> bool:
		return DeviceTable.device(n) is TimeBomb and n.get_parent() == _root)
	check(bombs.size() == 1, "one time bomb (%d)" % bombs.size())
	mode.ui.material_chosen.emit(Mat.TIMBER)
	check(mode.item == &"" and mode.material == Mat.TIMBER, "and picking a material unpicks the item")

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
