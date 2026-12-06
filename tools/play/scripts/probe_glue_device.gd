# tools/play/play.sh probe_glue_device
# A fan and a hover plate carried toward a slab lying on the ground, from several offsets: what does the preview pick?
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(-3, 0.5, -4))
	var fan := await spawn(&"fan", ground + Vector3(2, 0.6, -4))
	var plate := await spawn(&"hover_plate", ground + Vector3(5, 0.6, -4))
	await walk_to(ground + Vector3(-1, 0, 0), 0.5)
	await wait(1.0)
	for dev: RigidBody3D in [fan, plate]:
		await grab(dev)
		for off: Vector3 in [Vector3(1.6, 0.6, 0), Vector3(1.6, 0.0, 0), Vector3(0, 1.0, 0), Vector3(2.2, 0.8, 1.0), Vector3(0.8, 0.8, 0.8)]:
			await carry_to(bonds.get_part_transform(slab).origin + off)
			await wait(0.3)
			var c := hand.get_bond_candidate()
			note("%s at slab %s: %s" % [dev.name, off, "none" if c.is_empty() else ("ANCHOR" if c.anchor else str(c.other.name))])
		await drop()
