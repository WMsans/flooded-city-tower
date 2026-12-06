# tools/play/play.sh shake_apart
# Five blocks glued in a row, the middle one grabbed and shaken off: two builds of two remain, and the hand holds one.
extends PlayLib


func _play() -> void:
	var row: Array[RigidBody3D] = [await spawn(&"block", ground + Vector3(-3, 0.6, -3))]
	for i in 4: # set out well apart, so each glue can only find the end of the row
		row.append(await spawn(&"block", ground + Vector3(-5 + i * 3.0, 0.6, 5)))
	await walk_to(ground + Vector3(0, 0, 1), 0.5)
	await wait(1.0)
	for i in range(1, 5):
		await attach(row[i], bonds.get_part_transform(row[i - 1]).origin + Vector3(1.7, 0, 0), [], "block %d" % i) # blocks are 1.3 m wide: leave a gap and let the glue close it, or the carry pushes the target away
	expect(bonds.get_parts(row[0]).size() == 5, "five blocks in one build (%d)" % bonds.get_parts(row[0]).size())
	await shot("the row")
	await grab(row[2])
	await shot("holding the middle")
	expect(await unglue(), "shaking it off")
	await wait(0.5)
	await shot("after the shake")
	expect(bonds.get_parts(row[2]).size() <= 1, "the middle block is on its own")
	expect(bonds.get_parts(row[0]).size() == 2 and bonds.get_parts(row[4]).size() == 2, "two builds of two remain (%d, %d)" % [bonds.get_parts(row[0]).size(), bonds.get_parts(row[4]).size()])
	expect(hand.is_holding() and hand.part == row[2], "and the hand still holds it")
	await drop()
