# Parts freed while a verb is still running: each verb must log and return false, not error (tests/play_harness.sh).
extends PlayLib


func _play() -> void:
	var a := await spawn(&"block", ground + Vector3(-6, 0.6, 6))
	var b := await spawn(&"stabilizer", ground + Vector3(6, 0.6, -6))
	await look(180.0, 0.0) # face away, so the turns take a while
	create_timer(0.1).timeout.connect(a.queue_free)
	expect(not await grab(a), "a grab whose part goes while turning to it is refused")
	await look(180.0, 0.0)
	create_timer(0.1).timeout.connect(b.queue_free)
	expect(not await switch(b), "a switch whose part goes while walking to it is refused")
