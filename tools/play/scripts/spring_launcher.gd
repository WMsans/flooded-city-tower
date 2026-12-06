# tools/play/play.sh spring_launcher
# A spring on the ground, switched on; a block dropped onto it should be thrown up.
extends PlayLib


func _play() -> void:
	var spring := await spawn(&"spring", ground + Vector3(-4, 0.3, -4))
	var block := await spawn(&"block", ground + Vector3(-1, 0.6, -4))
	await walk_to(ground + Vector3(-2.5, 0, -1), 0.5)
	await wait(1.0)
	await turn_on(spring)
	await grab(block)
	await carry_to(bonds.get_part_transform(spring).origin + Vector3(0, 2.0, 0))
	await drop()
	var top := 0.0
	for i in 3 * FPS:
		top = maxf(top, bonds.get_part_transform(block).origin.y)
		await physics_frame
	await shot("after the launch")
	var rise := top - (bonds.get_part_transform(spring).origin.y + 2.0)
	expect(rise > 3.0, "the block was thrown up (%.1f m above where it was dropped)" % rise)
