# tools/play/play.sh probe_switch_cause
# Which step switches a device on: a 45 degree turn while held, or the glue? A fan in the air and a fan near a slab.
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(0, 0.5, -3))
	var a := await spawn(&"fan", ground + Vector3(3, 0.6, -3))
	var b := await spawn(&"fan", ground + Vector3(-3, 0.6, -3))
	await walk_to(ground + Vector3(0, 0, 0.5), 0.5)
	await wait(1.0)
	await grab(a)
	await carry_to(ground + Vector3(3, 3.0, -3)) # well clear of everything
	for i in 4:
		await rotate(&"left")
		await wait(0.3)
		log_line("probe", "turn %d in the air: %s" % [i + 1, "ON" if DeviceTable.device(a).active else "off"])
	await carry_to(bonds.get_part_transform(slab).origin + Vector3(1.6, 0.3, 0))
	log_line("probe", "next to the slab: %s" % ("ON" if DeviceTable.device(a).active else "off"))
	await glue()
	await wait(0.3)
	log_line("probe", "after the glue: %s" % ("ON" if DeviceTable.device(a).active else "off"))
	expect(not DeviceTable.device(a).active, "turning and gluing a fan leaves it off")
	await drop()
	await grab(b)
	await carry_to(bonds.get_part_transform(slab).origin + Vector3(-1.6, 0.3, 0))
	await rotate(&"left")
	await wait(0.3)
	log_line("probe", "a turn right next to the slab: %s" % ("ON" if DeviceTable.device(b).active else "off"))
	expect(not DeviceTable.device(b).active, "a turn beside the slab leaves it off")
	await drop()
