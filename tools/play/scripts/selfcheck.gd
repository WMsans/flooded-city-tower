# tools/play/play.sh selfcheck
# Checks the surviving playground verbs: walking, looking at a spawned body, jumping, and refusing a freed body.
extends PlayLib


func _play() -> void:
	player.global_position = ground + Vector3(0, 0.2, 0)
	await until(10.0, func() -> bool: return city.world.is_area_ready(city.foundation_aabb().grow(4.0), true))
	var slab := await spawn(&"slab", ground + Vector3(0, 0.5, 3))
	expect(slab != null, "spawns a timber slab")
	await walk_to(ground + Vector3(0, 0, -1))
	await shot("parts")

	expect(await look_at_part(slab), "looks at the slab")
	await jump()
	await wait(0.5)

	var block := await spawn(&"block", ground + Vector3(-3, 0.6, 3))
	block.queue_free()
	await step(2)
	expect(not await look_at_part(block), "looking at a freed body is refused, not an error")
