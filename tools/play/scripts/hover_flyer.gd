# tools/play/play.sh hover_flyer
# A slab between two hover plates, switched on in the air: it should hold where it was switched on.
extends PlayLib


func _play() -> void:
	var slab := await spawn(&"slab", ground + Vector3(-4, 0.5, 4))
	var plates: Array[RigidBody3D] = [await spawn(&"hover_plate", ground + Vector3(-1, 0.5, 6)), await spawn(&"hover_plate", ground + Vector3(1, 0.5, 6))]
	await walk_to(ground + Vector3(-4, 0, 1), 0.5)
	await attach(plates[0], bonds.get_part_transform(slab).origin + Vector3(-1.6, 0, 0), [], "plate left")
	await attach(plates[1], bonds.get_part_transform(slab).origin + Vector3(1.6, 0, 0), [], "plate right")
	expect(bonds.get_parts(slab).size() == 3, "two plates on the slab (%d)" % bonds.get_parts(slab).size())
	note("lift it 2 m, let go, and switch both plates on while it is still in the air")
	await grab(slab)
	await carry_to(bonds.get_part_transform(slab).origin + Vector3(0, 2, 0))
	await drop()
	await turn_on(plates[0])
	await turn_on(plates[1])
	var y0 := bonds.get_part_transform(slab).origin.y
	await shot("switched on")
	await wait(5.0)
	await shot("after 5 s")
	var y1 := bonds.get_part_transform(slab).origin.y
	expect(absf(y1 - y0) < 0.3, "it holds its height (%.2f -> %.2f)" % [y0, y1])
