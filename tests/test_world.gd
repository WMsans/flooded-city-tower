# tests/run.sh world
# The game's scene: it streams in, the player stands on the wreck, the flood is the engine's flood; and a build left
# where no player is stays put.
extends TestLib


func _run() -> void:
	var main: Node = load("res://game/main.tscn").instantiate()
	var got := [false]
	var city: CityWorld = main.get_node("City")
	city.run_seed = 7
	var player: Player = main.get_node("Player")
	var ready_at := [Vector3.INF]
	city.ready_to_play.connect(func() -> void:
		got[0] = true
		ready_at[0] = player.global_position)
	_root.add_child(main)
	check(not player.active, "the player starts held still")
	var start := player.global_position
	check(await until(60.0, func() -> bool: return got[0]), "the city is ready within 60 s")
	check(ready_at[0].is_equal_approx(start), "and the player has not moved while it streamed in")
	check(await until(5.0, func() -> bool: return player.active), "then the player may move")
	await wait(2.0)
	check(player.is_on_floor() and player.floor_collider() == main.wreck, "standing on the wreck (%s)" % [player.floor_collider()])
	check(player.is_in_group(&"player"), "in its group")
	check(city.foundation_aabb().has_point(Vector3(0, 1, 0)) and not city.foundation_aabb().has_point(Vector3(4, 1, 0)), "the foundation's box")
	check(is_equal_approx(city.flood.level, 0.0) and is_equal_approx(city.world.flood_height, 0.0), "the flood starts at 0")

	print("flood")
	# Seed 7's start is outside the player viewer's chemistry radius at WORLD_SCALE 1.5, so watch the foundation
	# with a viewer of its own for the chemistry checks here.
	var origin_viewer := VoxelViewer.new()
	origin_viewer.position = Vector3(0, 4, 0)
	origin_viewer.chemistry_distance = 40.0
	_root.add_child(origin_viewer)
	var at := Vector3(-1.8, 3, 0)
	city.world.build_box(Transform3D(Basis(), at), Vector3(1.5, 1.0, 1.5), Mat.TIMBER, true)
	await settle(city.world)
	var part: RigidBody3D = city.bodies.tear_box(Transform3D(Basis(), at), Vector3(0.5, 0.5, 0.5), 250)
	check(part != null, "a timber part on the foundation")
	var f: VoxelFragment = city.bodies.fragment_of(part)
	part.freeze = true
	city.world.add_element_sphere(part.global_position, 1.5, {"temperature": 600.0, "fire_strength": 1.0}, 1.0)
	check(await until(5.0, func() -> bool: return f.is_burning()), "burns")
	city.flood.level = 5.0
	check(is_equal_approx(city.world.flood_height, 5.0), "raising the flood raises the engine's")
	check(is_equal_approx(city.flood.depth_at(Vector3(0, 1, 0)), 4.0) and city.flood.depth_at(Vector3(0, 9, 0)) < 0.0, "depth_at")
	check(await until(3.0, func() -> bool: return not f.is_burning()), "and puts it out within 3 s")
	city.flood.level = 0.0
	city.flood.rise_to(2.0, 1.0)
	await wait(0.5)
	check(city.flood.level > 0.3 and city.flood.level < 1.7, "rise_to rises over time (%.2f)" % city.flood.level)
	await wait(1.0)
	check(is_equal_approx(city.flood.level, 2.0), "to where it was told")

	print("a build left behind")
	origin_viewer.queue_free()
	main.queue_free()
	await step(5)
	var c := await city()
	var viewer: VoxelViewer
	for n in _root.get_children():
		if n is VoxelViewer:
			viewer = n
	var spot := Vector3(-10, 12, 10)
	c.world.build_box(Transform3D(Basis(), spot), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	await settle(c.world)
	var body := c.bodies.tear_box(Transform3D(Basis(), spot), Vector3(0.5, 0.25, 0.5), 250)
	c.world.dig_box(Transform3D(Basis(), spot), Vector3(1, 1, 1), 250, true)
	body.global_position = Vector3(-1.5, 2.3, -1.5)
	await rest([body])
	await wait(0.5)
	viewer.global_position = Vector3(300, 4, 0)
	for i in 6: # something nudges it while no one is near: a sleeping body would never notice the ground gone
		await wait(0.5)
		body.sleeping = false
	viewer.global_position = Vector3(0, 4, 0)
	await until(10.0, func() -> bool: return c.world.is_area_ready(AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12)), true))
	await wait(1.0)
	check(body.global_position.y > 1.5, "the body is still on the pad (%.1f)" % body.global_position.y)
	check(not body.freeze, "and loose again")

	print("visible_ready_box")
	c.queue_free()
	for n in _root.get_children():
		if n is VoxelViewer:
			n.queue_free()
	await step(5)
	var vc: CityWorld = load("res://game/world/city_world.tscn").instantiate()
	vc.run_seed = 7
	vc.visible_ready_box = AABB(vc.ready_box.position + Vector3(30.0, 0.0, 0.0), vc.ready_box.size)
	var ready2 := [false]
	vc.ready_to_play.connect(func() -> void: ready2[0] = true)
	var viewer2 := VoxelViewer.new()
	viewer2.view_distance = 64.0
	viewer2.chemistry_distance = 40.0
	viewer2.position = Vector3(0, 4, 0)
	_root.add_child(viewer2)
	_root.add_child(vc)
	check(await until(60.0, func() -> bool: return ready2[0]),
		"visible_ready_box 30 m from ready_box meshes without hanging")
	check(vc.world.is_area_ready(vc.visible_ready_box, false), "visible_ready_box is meshed (mesh-only)")
	vc.queue_free()
	viewer2.queue_free()
	await step(5)
