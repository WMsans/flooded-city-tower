# tools/play/play.sh selfcheck
# The verbs themselves: grab, rotate, glue, switch, and a grab of something that is gone. If one fails because the game
# misbehaves rather than the harness, that is a finding.
extends PlayLib


func _play() -> void:
	var c := city.foundation_aabb().get_center()
	c.y = city.foundation_aabb().end.y
	var slab := await spawn(&"slab", c + Vector3(0, 0.5, 3))
	var fan := await spawn(&"fan", c + Vector3(2.5, 0.6, 3))
	await walk_to(c + Vector3(0, 0, -1))
	await shot("parts")

	expect(await grab(fan), "grabs the fan")
	var before := bonds.get_part_transform(fan).basis.orthonormalized()
	await rotate(&"left")
	await wait(0.5)
	var after := bonds.get_part_transform(fan).basis.orthonormalized()
	var turned := rad_to_deg(before.get_rotation_quaternion().angle_to(after.get_rotation_quaternion()))
	expect(absf(turned - 45.0) < 2.0, "rotates 45 degrees (%.1f)" % turned)

	await look_at_part(slab)
	await pull(-2)
	await wait(0.5)
	await shot("preview")
	var cand := hand.get_bond_candidate()
	expect(not cand.is_empty(), "a glue preview")
	expect(await glue(), "glues")
	if not cand.is_empty() and cand.anchor: # finding F6: beside a part on the ground the preview may pick the ground
		expect(bonds.is_anchored(fan), "pinned to the ground, as the preview showed")
	elif not cand.is_empty():
		expect(bonds.get_parts(fan).has(cand.other), "joined to %s, as the preview showed" % cand.other.name)
	await drop()
	await wait(1.0)
	if DeviceTable.device(fan).active:
		note("the fan is on before any switch (finding F1: carrying it switched it on)")
	await shot("glued")

	var stab := await spawn(&"stabilizer", c + Vector3(-3, 0.6, -2))
	await wait(1.0)
	expect(await switch(stab), "switches a lone device")
	expect(DeviceTable.device(stab).active, "and it is on")

	var block := await spawn(&"block", c + Vector3(-3, 0.6, 3))
	block.queue_free()
	await step(2)
	expect(not await grab(block), "a grab of a freed part is refused, not an error")
