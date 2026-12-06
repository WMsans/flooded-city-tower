# tools/play/play.sh probe_bump_switch
# Does carrying a device into something switch it? Press a held fan slowly against a slab, without gluing, and watch
# its state. In TotK only a strike switches a device.
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(0, 0.5, -3))
	var fan := await spawn(&"fan", ground + Vector3(3, 0.6, -3))
	await walk_to(ground + Vector3(1.5, 0, 0), 0.5)
	await wait(1.0)
	expect(not DeviceTable.device(fan).active, "the fan starts off")
	await grab(fan)
	expect(not DeviceTable.device(fan).active, "grabbing it leaves it off")
	await carry_to(bonds.get_part_transform(slab).origin + Vector3(1.6, 0.2, 0))
	expect(not DeviceTable.device(fan).active, "carrying it near the slab leaves it off")
	note("now push it into the slab's edge, one wheel notch at a time")
	await look_at(bonds.get_part_transform(slab).origin)
	for i in 4:
		await pull(1)
		await wait(0.3)
		log_line("probe", "notch %d: fan %s, speed %.2f" % [i + 1, "ON" if DeviceTable.device(fan).active else "off", hand.body.linear_velocity.length() if hand.is_holding() else -1.0])
	await shot("pressed into the slab")
	expect(not DeviceTable.device(fan).active, "pressing it against the slab leaves it off")
	await drop()
