# tools/play/play.sh probe_glue_beside
# Bring a block beside another that rests on the ground, as for a wall: does the glue go to the block, or pin it to
# the ground? Then the same 1 m up in the air.
extends PlayLib


func _play() -> void:
	var base := await spawn(&"block", ground + Vector3(-3, 0.6, -4))
	var low := await spawn(&"block", ground + Vector3(2, 0.6, -4))
	await walk_to(ground + Vector3(-1, 0, 0), 0.5)
	await wait(1.0)
	await grab(low)
	await carry_to(bonds.get_part_transform(base).origin + Vector3(1.3, 0, 0))
	await shot("beside, on the ground")
	var c := hand.get_bond_candidate()
	expect(not c.is_empty() and c.other == base, "the preview picks the block beside it, not the ground (%s)" % ("none" if c.is_empty() else c.other.name))
	await carry_to(bonds.get_part_transform(base).origin + Vector3(1.3, 0.6, 0))
	c = hand.get_bond_candidate()
	note("half a block up: preview %s" % ("none" if c.is_empty() else c.other.name))
	await glue()
	expect(bonds.get_parts(base).has(low), "it glued to the block")
	await drop()
