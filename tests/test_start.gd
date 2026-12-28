# tests/run.sh start
# The start: on a floating timber wreck in open water, within 200 m of the nearest place, the same for a seed every time.
extends TestLib


## The XZ distance from `at` to the nearest place's box, floating islands and spires aside.
func _nearest_poi_gap(g: CityTerrainGenerator, at: Vector3) -> float:
	var best := INF
	for poi: Dictionary in g.get_pois():
		if poi.kind == &"floating_island" or poi.kind == &"spire":
			continue
		var box: AABB = poi.aabb
		var dx := maxf(maxf(box.position.x - at.x, at.x - box.end.x), 0.0)
		var dz := maxf(maxf(box.position.z - at.z, at.z - box.end.z), 0.0)
		best = minf(best, Vector2(dx, dz).length())
	return best


func _run() -> void:
	print("where")
	for s in [1, 2, 3, 4, 5]:
		var g := CityTerrainGenerator.new()
		g.seed = s
		var at := Start.find(g)
		var open := true
		for dx: float in [-2.5, 0.0, 2.5]:
			for dz: float in [-2.5, 0.0, 2.5]:
				for dy: float in [-0.5, 0.5]:
					if g.is_solid(at + Vector3(dx, dy, dz)):
						open = false
		check(open, "seed %d: open water within 2.5 m / 0.5 m (%s)" % [s, at])
		check(_nearest_poi_gap(g, at) <= 200.0, "seed %d: within 200 m of a place (%.0f m)" % [s, _nearest_poi_gap(g, at)])
		var relic: Vector3 = g.get_spawn_points(&"starter_relic")[0]
		check(at.length() >= 20.0 and at.length() <= 30.0, "seed %d: 20-30 m from the pier (%.1f m)" % [s, at.length()])
		var start_xz := Vector2(at.x, at.z).normalized()
		var relic_xz := Vector2(relic.x, relic.z).normalized()
		check(start_xz.dot(relic_xz) < -0.95, "seed %d: opposite the Starter Pier relic (dot %.2f)" % [s, start_xz.dot(relic_xz)])
		check(Start.aim_target(g).is_equal_approx(relic + Vector3.UP * 1.0), "seed %d: aim target on Bloody Burn" % s)
		check(Start.find(g) == at, "seed %d: the same every time" % s)

	print("on the wreck")
	var main: Node = load("res://game/main.tscn").instantiate()
	main.get_node("City").run_seed = 7
	var ready := [false]
	(main.get_node("City") as CityWorld).ready_to_play.connect(func() -> void: ready[0] = true)
	_root.add_child(main)
	var main_city: CityWorld = main.get_node("City")
	check(await until(30.0, func() -> bool: return ready[0]), "ready_to_play within 30 s")
	check(main_city.world.is_area_ready(main_city.visible_ready_box, false), "Starter Pier meshed at ready")
	var p: Player = main.get_node("Player")
	var forward := -p.camera.global_basis.z
	var to_aim := (Start.aim_target(main_city.generator) - p.camera.global_position).normalized()
	check(rad_to_deg(forward.angle_to(to_aim)) <= 5.0,
		"the player faces Bloody Burn across the pier (%.1f deg)" % rad_to_deg(forward.angle_to(to_aim)))
	var wreck: RigidBody3D = main.wreck
	check(wreck != null, "a wreck")
	check(main_city.debris.piece_count() == 6, "wreck spawns 6 debris shards (%d)" % main_city.debris.piece_count())
	var shards := main_city.debris.get_children()
	var mats_ok := shards.size() == 6
	var dist_ok := shards.size() == 6
	for sh in shards:
		var rb := sh as RigidBody3D
		if rb == null or not int(rb.get_meta(&"material_id", -1)) in [Mat.FOAM, Mat.TIMBER]:
			mats_ok = false
		if rb == null or Vector2(rb.global_position.x - wreck.global_position.x, rb.global_position.z - wreck.global_position.z).length() > 6.0:
			dist_ok = false
	check(mats_ok, "shards are buoyant foam or timber")
	check(dist_ok, "shards spawn within 6 m of the wreck")
	check(await until(5.0, func() -> bool: return p.floor_collider() is RigidBody3D), "the player stands on the wreck")
	await wait(3.0) # a wreck with a rider on it bobs, and never sleeps
	check(is_instance_valid(wreck) and wreck.global_position.y > -0.5, "the wreck floats (%.2f)" % wreck.global_position.y)
	var float_ok := shards.size() == 6
	for sh in shards:
		var rb := sh as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.global_position.y <= -0.5:
			float_ok = false
	check(float_ok, "all 6 shards stay afloat after 3 s")
	# Clear floating salvage from the sailing lane: chunks are solid now, and a collision stops the wreck.
	main_city.flotsam.set_physics_process(false)
	for n in main_city.debris.get_children():
		if n.has_meta(&"floating_chunk"):
			n.queue_free()
	await step(2)
	p.is_local = false
	p.rotation.y = main_city.generator.get_starter_pier_yaw() + PI * 0.5
	p.camera.rotation.x = 0.0
	p.sprayer.tank.held.clear()
	p.sprayer.tank.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
	var w0 := Vector2(wreck.global_position.x, wreck.global_position.z)
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await wait(2.0)
	var w_cruise := Vector2(wreck.global_position.x, wreck.global_position.z)
	await wait(2.0)
	var w_now := Vector2(wreck.global_position.x, wreck.global_position.z)
	var wreck_speed := (w_now - w_cruise).length() / 2.0
	p.intent = {"move": Vector2.ZERO, "spray": false}
	check(wreck_speed >= 6.5 and wreck_speed <= 8.0,
		"the starting timber wreck sails by sea-water recoil at ~6.5-8.0 m/s (%.2f m/s, d=%.1f m)" % [
			wreck_speed, (w_now - w0).length()])
	check(p.floor_collider() == wreck, "the sailor still stands on the wreck while sailing")
	main.queue_free()
	await step(5)

	print("far out")
	for s in [1, 2, 3]: # the start can be beyond the player's sight of the pad: the run waits on the start, not the pad
		var far: Node = load("res://game/main.tscn").instantiate()
		far.get_node("City").run_seed = s
		_root.add_child(far)
		var o: Vector3 = (far.get_node("Player") as Player).global_position
		check(await until(30.0, func() -> bool: return far.wreck != null), "seed %d: the run starts %.0f m out" % [s, Vector2(o.x, o.z).length()])
		far.queue_free()
		await step(5)
