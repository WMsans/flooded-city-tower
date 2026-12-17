# Bodies freed while a verb is still running: each verb must log and return false, not error (tests/play_harness.sh).
extends PlayLib


func _play() -> void:
	player.global_position = ground + Vector3(0, 0.2, 0)
	await until(10.0, func() -> bool: return city.world.is_area_ready(city.foundation_aabb().grow(4.0), true))
	var a := await spawn(&"block", ground + Vector3(-6, 0.6, 6))
	var b := await spawn(&"block", ground + Vector3(6, 0.6, -6))
	await look(180.0, 0.0) # face away, so the turns take a while
	create_timer(0.1).timeout.connect(a.queue_free)
	expect(not await look_at_part(a), "a look whose body goes while turning to it is refused")
	await look(0.0, 0.0)
	create_timer(0.1).timeout.connect(b.queue_free)
	expect(not await look_at_part(b), "another look whose body goes while turning is refused")
