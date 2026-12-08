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
	check(player.is_in_group(&"player") and player.is_in_group(&"tk_rider"), "in its groups")
	check(city.foundation_aabb().has_point(Vector3(0, 1, 0)) and not city.foundation_aabb().has_point(Vector3(9, 1, 0)), "the foundation's box")
	check(city.world.has_meta(&"tk_anchor"), "builds can be pinned to the city")
	check(is_equal_approx(city.flood.level, 0.0) and is_equal_approx(city.world.flood_height, 0.0), "the flood starts at 0")

	print("flood")
	var at := Vector3(-5, 3, 0)
	city.world.build_box(Transform3D(Basis(), at), Vector3(1.5, 1.0, 1.5), Mat.TIMBER, true)
	await settle(city.world)
	var part: RigidBody3D = city.bridge.tear_box(Transform3D(Basis(), at), Vector3(0.5, 0.5, 0.5), 250)
	check(part != null, "a timber part on the foundation")
	var f: VoxelFragment = city.bridge.fragment_of(part)
	city.bonds.set_anchored(part, true)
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
	main.queue_free()
	await step(5)
	var c := await city()
	var viewer: VoxelViewer
	for n in _root.get_children():
		if n is VoxelViewer:
			viewer = n
	var parts: Array[RigidBody3D] = []
	for i in 2:
		var spot := Vector3(-10 + i * 3.0, 12, 10)
		c.world.build_box(Transform3D(Basis(), spot), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
		await settle(c.world)
		var torn := c.bridge.tear_box(Transform3D(Basis(), spot), Vector3(0.5, 0.25, 0.5), 250)
		c.world.dig_box(Transform3D(Basis(), spot), Vector3(1, 1, 1), 250, true)
		torn.global_position = Vector3(-3 + i * 1.0, 2.3, -3)
		parts.append(torn)
	await rest(parts)
	c.bonds.bond(parts[0], parts[1])
	await wait(0.5)
	var build_part := parts[0]
	viewer.global_position = Vector3(300, 4, 0)
	for i in 6: # something nudges it while no one is near: a sleeping build would never notice the ground gone
		await wait(0.5)
		var body := c.bonds.body_of(build_part)
		if body:
			body.sleeping = false
	viewer.global_position = Vector3(0, 4, 0)
	await until(10.0, func() -> bool: return c.world.is_area_ready(AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12)), true))
	await wait(1.0)
	check(build_part.global_position.y > 1.5, "the build is still on the pad (%.1f)" % build_part.global_position.y)
	check(not c.bonds.is_anchored(build_part), "and loose again")
