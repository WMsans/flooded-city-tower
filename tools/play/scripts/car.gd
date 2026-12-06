# tools/play/play.sh car
# A slab, four wheels on its sides, a steering stick on top. Stand on it and push forward: it should drive.
extends PlayLib


func _play() -> void:
	var at := ground + Vector3(-3, 0.5, -3)
	var slab := await spawn(&"slab", at)
	var wheels: Array[RigidBody3D] = []
	for i in 4:
		wheels.append(await spawn(&"wheel", ground + Vector3(-6 + i * 1.5, 0.6, 2)))
	var stick := await spawn(&"steering_stick", ground + Vector3(0, 0.6, 2))
	await walk_to(ground + Vector3(-3, 0, 0), 0.5)
	note("a wheel's axle is its Z: turn it twice so the axle points across the car (along x); hold it 0.3 m above the slab's middle, or its rim is pressed into the ground and it falls flat; the glue squares it up (auto_rotate)")
	var corners := [Vector3(-1.8, 0.3, -0.6), Vector3(1.8, 0.3, -0.6), Vector3(-1.8, 0.3, 0.6), Vector3(1.8, 0.3, 0.6)] # a gap the glue closes: carried flush, a wheel shoves the slab round
	for i in 4:
		var spot: Vector3 = bonds.get_part_transform(slab).origin + corners[i]
		await grab(wheels[i])
		await carry_to(spot)
		expect(await face(wheels[i], Vector3.BACK, Vector3.RIGHT, true, 8, 0.8), "wheel %d's axle across the car, give or take 35 degrees (the glue squares it)" % i)
		await wait(0.3)
		await shot("preview-wheel %d" % i)
		await glue()
		await drop()
	expect(bonds.get_parts(slab).size() == 5, "four wheels on the slab (%d parts)" % bonds.get_parts(slab).size())
	await attach(stick, bonds.get_part_transform(slab).origin + Vector3(0, 0.7, 0.5), [], "stick")
	expect(bonds.get_parts(slab).has(stick), "the stick is on")
	for i in 4:
		note("wheel %d axle %s at %s (offset from the slab %s)" % [i, bonds.get_part_transform(wheels[i]).basis.z.snapped(Vector3.ONE * 0.01), bonds.get_part_transform(wheels[i]).origin.snapped(Vector3.ONE * 0.01), (bonds.get_part_transform(wheels[i]).origin - bonds.get_part_transform(slab).origin).snapped(Vector3.ONE * 0.01)])
	await shot("car built")
	note("get on: walk at it and jump")
	player.intent.move = Vector2(0, -1)
	await look_at(bonds.get_part_transform(slab).origin)
	await jump()
	await walk_to(bonds.get_part_transform(slab).origin, 0.4, 3.0)
	await wait(0.5)
	await shot("on the car")
	var on_it := player.state == Player.SEATED
	expect(on_it, "standing on the car seats the player at the stick (state %d)" % player.state)
	var from := bonds.get_part_transform(slab).origin
	var island := bonds.body_of(slab)
	for i in 6:
		await key(&"move_forward", 0.5)
		note("t+%.1f v %s yaw rate %.2f" % [i * 0.5, island.linear_velocity.snapped(Vector3.ONE * 0.01), island.angular_velocity.y])
	await shot("after driving 3 s")
	var moved := bonds.get_part_transform(slab).origin.distance_to(from)
	expect(moved > 3.0, "the car drove (%.1f m)" % moved)
