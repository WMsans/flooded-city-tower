# tools/play/play.sh snap_planks
# Glue a plank on top of another, spawned at 0, 20, 45 and 90 degrees of yaw (the hand then turns it with the camera).
# UltraHand squares a join that is within adjust_axis_angle (10 degrees) of square; TotK does the same. Logs the
# relative yaw just before and after each glue.
extends PlayLib


func _play() -> void:
	var angles := [0.0, 20.0, 45.0, 90.0]
	await walk_to(ground + Vector3(0, 0, 2), 0.5)
	for i in angles.size():
		var base := await spawn(&"plank", ground + Vector3(-4.5 + i * 3.0, 0.6, -2))
		var top := await spawn(&"plank", ground + Vector3(-4.5 + i * 3.0, 0.6, 5), angles[i])
		await wait(1.0)
		await grab(top)
		await carry_to(bonds.get_part_transform(base).origin + Vector3(0, 0.6, 0))
		var before := _yaw(base, top)
		await shot("plank %d before" % angles[i])
		await glue()
		await drop()
		var after := _yaw(base, top)
		var near_square := absf(fposmod(before + 45.0, 90.0) - 45.0)
		note("spawned at %d: %.1f before the glue, %.1f after" % [angles[i], before, after])
		expect(bonds.get_parts(base).has(top), "the plank spawned at %d is glued to the one below" % angles[i])
		if near_square < 10.0:
			expect(absf(fposmod(after + 45.0, 90.0) - 45.0) < 0.5, "%.1f from square before: squared after (%.1f)" % [near_square, after])
	await shot("all four")


func _yaw(base: RigidBody3D, top: RigidBody3D) -> float:
	var rel := bonds.get_part_transform(base).basis.orthonormalized().inverse() * bonds.get_part_transform(top).basis.orthonormalized()
	return rad_to_deg(rel.get_euler().y)
