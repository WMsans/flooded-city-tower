# tools/play/play.sh probe_ride_stick
# Stand on a slab with a steering stick and a fan, push forward: TotK flies or drives it. Then try to walk off.
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(-3, 0.5, -3))
	var stick := await spawn(&"steering_stick", ground + Vector3(1, 0.6, -5))
	var fan := await spawn(&"fan", ground + Vector3(1, 0.6, -1))
	await walk_to(ground + Vector3(-3, 0, 0), 0.5)
	await attach(stick, bonds.get_part_transform(slab).origin + Vector3(0, 0.75, 0.4), [], "stick")
	await attach(fan, bonds.get_part_transform(slab).origin + Vector3(0, 0.6, -0.9), [], "fan")
	expect(bonds.get_parts(slab).size() == 3, "slab, stick and fan are one build (%d)" % bonds.get_parts(slab).size())
	await look_at(bonds.get_part_transform(slab).origin)
	player.intent.move = Vector2(0, -1)
	await jump()
	await wait(1.0)
	player.intent.move = Vector2.ZERO
	await wait(0.5)
	await shot("on the build")
	var d: SteeringStick = DeviceTable.device(stick)
	note("player state %d (4 = SEATED), stick piloted %s, read_input %s" % [player.state, d.piloted, d.read_input])
	var from := bonds.get_part_transform(slab).origin
	await key(&"move_forward", 2.0)
	var moved := bonds.get_part_transform(slab).origin.distance_to(from)
	expect(d.piloted, "standing at the stick pilots it")
	expect(moved > 1.0 or DeviceTable.device(fan).active, "pushing forward does something (moved %.1f m, fan %s)" % [moved, DeviceTable.device(fan).active])
	note("TotK: standing at the stick holds the player there (the move keys steer the build); a jump gets off")
	var off := false
	player.intent.jump = true
	for i in 60:
		await physics_frame
		player.intent.jump = false
		off = off or player.state != Player.SEATED
	expect(off, "a jump takes the player off the stick, in the air (landing on the build seats them again)")
	await shot("after jumping off")
