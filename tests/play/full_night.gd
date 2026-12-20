# tools/play/play.sh tests/play/full_night.gd
# The full-night smoke play: stands on the start wreck, siphons and sprays, and fast-forwards the clock through
# Day 1, Night 1 and into Day 2.
extends PlayLib

const STEP_TIME := 10.0 ## seconds of run time each fast-forward step


func _play() -> void:
	note("full night: on the start wreck")
	expect(player.global_position.distance_to(main._start_at) < 3.0,
		"player stands at the start wreck (at %s, wreck %s)" % [_v(player.global_position), _v(main._start_at)])
	var sea := player.global_position + Vector3(0, 0, -2.5)
	sea.y = city.flood.level
	await look_at(sea)
	player.intent.siphon = true
	await wait(2.0)
	player.intent.siphon = false
	var tank := player.sprayer.tank
	expect(tank.amount_of(Mat.WATER) > 10, "siphons the sea (%d units of water)" % tank.amount_of(Mat.WATER))

	var clock := main.get_node(^"RunClock") as RunClock
	clock.start()
	await look_at(player.global_position + Vector3(0, 0.5, -8))
	var held := tank.total()
	player.intent.spray = true
	await wait(0.3)
	player.intent.spray = false
	expect(tank.total() < held, "sprays by day (%d left of %d)" % [tank.total(), held])

	var chunks := 0
	while not (clock.night == 2 and clock.phase == RunClock.DAY) and chunks < 120:
		chunks += 1
		clock.step_time(STEP_TIME)
		await step(4)
		if chunks % 2 == 0:
			await look_at(player.global_position + Vector3(0, 0.5, -8))
			player.intent.spray = true
			await step(6)
			player.intent.spray = false
		else:
			var sea_now := player.global_position + Vector3(0, 0, -2.5)
			sea_now.y = city.flood.level
			await look_at(sea_now)
			player.intent.siphon = true
			await step(6)
			player.intent.siphon = false
	expect(clock.night == 2 and clock.phase == RunClock.DAY,
		"fast-forwards Day 1 and Night 1 into Day 2 (night %d, phase %d)" % [clock.night, clock.phase])
	expect(player.state != Player.DEAD, "the player lives into Day 2 (state %d, hp %.0f)" % [player.state, player.health])
	await shot("day 2")
