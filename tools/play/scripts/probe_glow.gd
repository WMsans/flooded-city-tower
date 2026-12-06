# tools/play/play.sh probe_glow
# What the hand draws: held glow, target glow and glue goo while carrying a block to another, then after the glue and the drop.
extends PlayLib


func _glowed(p: RigidBody3D) -> int:
	var n := 0
	for g: GeometryInstance3D in p.find_children("*", "GeometryInstance3D", true, false):
		if g.material_overlay != null:
			n += 1
	return n


func _play() -> void:
	var base := await spawn(&"block", ground + Vector3(-3, 1.6, -4))
	var low := await spawn(&"block", ground + Vector3(2, 0.6, -4))
	await walk_to(ground + Vector3(-1, 0, 0), 0.5)
	await wait(1.0)
	await look_at_part(low)
	await shot("aimed")
	await grab(low)
	await carry_to(bonds.get_part_transform(base).origin + Vector3(3, 0, 1))
	await shot("held, far from the target")
	expect(_glowed(low) > 0, "the held block is glowing")
	await carry_to(bonds.get_part_transform(base).origin + Vector3(1.3, 0.4, 0))
	await wait(1.0)
	await shot("near the target")
	var c := hand.get_bond_candidate()
	expect(not c.is_empty() and c.other == base, "the preview picks the block")
	expect(_glowed(base) > 0, "the target block is glowing")
	await glue()
	await wait(0.3)
	await shot("glued, still held")
	await drop()
	await wait(0.5)
	await shot("dropped")
	expect(_glowed(low) == 0 and _glowed(base) == 0, "no glow once let go")
