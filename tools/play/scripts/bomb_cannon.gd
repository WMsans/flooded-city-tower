# tools/play/play.sh bomb_cannon
# A cannon glued to a slab, aimed at a pile of blocks and switched on; then a time bomb thrown at the pile.
extends PlayLib


func _play() -> void:
	var pile: Array[RigidBody3D] = []
	for i in 3:
		pile.append(await spawn(&"block", ground + Vector3(-5, 0.6 + i * 1.05, -6)))
	var slab := await spawn(&"slab", ground + Vector3(-5, 0.5, 1))
	var cannon := await spawn(&"cannon", ground + Vector3(-2, 0.6, 1))
	var bomb := await spawn(&"time_bomb", ground + Vector3(-2, 0.6, 3))
	await walk_to(ground + Vector3(-3, 0, 3), 0.5)
	note("the cannon fires along its -Z: as spawned that points at the pile (-z)")
	await attach(cannon, bonds.get_part_transform(slab).origin + Vector3(0, 0.6, 0), [], "cannon")
	var starts := pile.map(func(b: RigidBody3D) -> Vector3: return b.global_position)
	await turn_on(cannon)
	await wait(3.0)
	await shot("cannon after 3 s")
	await turn_on(bomb)
	await grab(bomb)
	await look_at(pile[0].global_position)
	await throw()
	await wait(4.0)
	await shot("after the bomb")
	var moved := 0
	for i in pile.size():
		if not is_instance_valid(pile[i]) or pile[i].global_position.distance_to(starts[i]) > 0.5:
			moved += 1
	expect(moved > 0, "the pile was hit (%d of %d blocks moved)" % [moved, pile.size()])
