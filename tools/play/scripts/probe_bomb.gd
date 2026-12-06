# tools/play/play.sh probe_bomb
# A time bomb switched on, picked up and thrown at a pile: when does it go off, and what flips its switch?
extends PlayLib


func _play() -> void:
	var pile: Array[RigidBody3D] = []
	for i in 3:
		pile.append(await spawn(&"block", ground + Vector3(-5, 0.6 + i * 1.05, -6)))
	var bomb := await spawn(&"time_bomb", ground + Vector3(-2, 0.6, 3))
	var d := DeviceTable.device(bomb) as TimeBomb
	await walk_to(ground + Vector3(-3, 0, 3), 0.5)
	await turn_on(bomb)
	await grab(bomb)
	await look_at(pile[0].global_position)
	await throw()
	for i in 20:
		await wait(0.25)
		if not is_instance_valid(d):
			note("bomb gone (exploded) at +%.2f s" % (i * 0.25))
			break
		note("+%.2f s active %s age %.2f exploded %s y %.2f" % [i * 0.25, d.active, d._age, d.exploded, bomb.global_position.y])
	var moved := 0
	for b in pile:
		if b.global_position.distance_to(ground + Vector3(-5, 0, -6)) > 3.0 or b.linear_velocity.length() > 0.5:
			moved += 1
	expect(moved > 0, "the pile was hit (%d moved)" % moved)
