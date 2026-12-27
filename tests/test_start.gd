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
		check(not g.is_solid(at + Vector3(0, -0.5, 0)) and not g.is_solid(at + Vector3(0, 0.5, 0)), "seed %d: open water (%s)" % [s, at])
		check(_nearest_poi_gap(g, at) <= 200.0, "seed %d: within 200 m of a place (%.0f m)" % [s, _nearest_poi_gap(g, at)])
		check(Start.find(g) == at, "seed %d: the same every time" % s)

	print("on the wreck")
	var main: Node = load("res://game/main.tscn").instantiate()
	main.get_node("City").run_seed = 7
	_root.add_child(main)
	var main_city: CityWorld = main.get_node("City")
	await main_city.ready_to_play
	var p: Player = main.get_node("Player")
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
	p.is_local = false
	p.rotation.y = 0.0
	p.camera.rotation.x = 0.0
	p.sprayer.tank.held.clear()
	p.sprayer.tank.fill(Mat.WATER, {}, Tank.BASE_CAPACITY)
	var wz0 := wreck.global_position.z
	p.intent = {"move": Vector2.ZERO, "spray": true}
	await wait(2.0)
	var wz_cruise := wreck.global_position.z
	await wait(2.0)
	var wreck_speed := (wreck.global_position.z - wz_cruise) / 2.0
	p.intent = {"move": Vector2.ZERO, "spray": false}
	check(wreck_speed >= 6.5 and wreck_speed <= 8.0,
		"the starting timber wreck sails by sea-water recoil at ~6.5-8.0 m/s (%.2f m/s, dz=%.1f m)" % [
			wreck_speed, wreck.global_position.z - wz0])
	check(p.floor_collider() == wreck, "the sailor still stands on the wreck while sailing")
	var float_ok := shards.size() == 6
	for sh in shards:
		var rb := sh as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.global_position.y <= -0.5:
			float_ok = false
	check(float_ok, "all 6 shards stay afloat after 3 s")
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
