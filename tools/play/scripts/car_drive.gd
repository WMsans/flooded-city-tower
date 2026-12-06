# tools/play/play.sh car_drive
# The car of `car`, welded exactly (setup, through the bond API: `car` builds it by hand, which is the harder test), then
# driven with the real keys: does a stick and four wheels drive, steer, and carry the player?
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(-3, 0.5, -3))
	var at := bonds.get_part_transform(slab).origin
	var wheels: Array[RigidBody3D] = []
	for c: Vector3 in [Vector3(-1.2, 0.3, -0.6), Vector3(1.2, 0.3, -0.6), Vector3(-1.2, 0.3, 0.6), Vector3(1.2, 0.3, 0.6)]:
		wheels.append(await spawn(&"wheel", at + c, 90.0)) # a wheel's axle is its Z: a quarter turn puts it along x
	var stick := await spawn(&"steering_stick", at + Vector3(0, 0.7, 0.5))
	for w in wheels:
		bonds.bond(w, slab)
	bonds.bond(stick, slab)
	expect(bonds.get_parts(slab).size() == 6, "six parts welded (%d)" % bonds.get_parts(slab).size())
	var sd0 := DeviceTable.device(stick) as SteeringStick
	note("stick active after welding: %s" % sd0.active)
	await wait(1.0)
	note("stick active 1 s later: %s" % sd0.active)
	await shot("car built")
	var was := sd0.active
	player.intent.move = Vector2.ZERO
	await walk_to(at, 0.4, 3.0)
	note("after walking to the car: stick active %s, player %s state %d" % [sd0.active, player.global_position.snapped(Vector3.ONE * 0.1), player.state])
	await jump()
	note("after the jump: stick active %s, player %s state %d" % [sd0.active, player.global_position.snapped(Vector3.ONE * 0.1), player.state])
	await walk_to(bonds.get_part_transform(slab).origin, 0.4, 3.0)
	await wait(0.5)
	expect(player.state == Player.SEATED, "standing on the car seats the player (state %d)" % player.state)
	var island := bonds.body_of(slab)
	var from := bonds.get_part_transform(slab).origin
	var sd := DeviceTable.device(stick) as SteeringStick
	var wd := wheels.map(func(w: RigidBody3D) -> Wheel: return DeviceTable.device(w) as Wheel)
	for i in 6:
		await key(&"move_forward", 0.5)
		note("t+%.1f stick active %s ridden %s piloted %s drive %.1f | wheels active %s down-frame %s (now %d) | v %s mass %.0f y %.2f | wheel axles %s" % [i * 0.5, sd.active, sd._ridden(), sd.piloted, sd.drive, wd.map(func(w: Wheel) -> bool: return w.active), island.get_meta(&"tk_wheels_down", -1), Engine.get_physics_frames(), island.linear_velocity.snapped(Vector3.ONE * 0.01), island.mass, bonds.get_part_transform(slab).origin.y, wheels.map(func(w: RigidBody3D) -> Vector3: return bonds.get_part_transform(w).basis.z.snapped(Vector3.ONE * 0.1))])
	var moved := bonds.get_part_transform(slab).origin.distance_to(from)
	note("forward 3 s: moved %.1f m, speed %.1f m/s" % [moved, island.linear_velocity.length()])
	expect(moved > 3.0, "the car drove (%.1f m)" % moved)
	await key(&"move_left", 2.0)
	note("steering left 2 s: yaw rate %.2f rad/s" % island.angular_velocity.y)
	await shot("after steering")
