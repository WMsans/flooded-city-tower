# tools/play/play.sh handcheck
# The tank-and-relics hand check (plan Task 9): big digs at 5, 15 and 30 m, a 12-stack tank on the HUD, a mixed spray onto
# the sea, Wide Coat with Mortar. Reads frame time and body counts into the report; judging them is the creator's.
extends PlayLib


## Frame time (ms, mean and worst) over `s` seconds of game time.
func _frame_times(s: float) -> String:
	var t0 := Time.get_ticks_usec()
	var n := 0
	var worst := 0.0
	var last := t0
	while float(Time.get_ticks_usec() - t0) < s * 1e6:
		await step(1)
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		n += 1
	return "%.1f ms mean, %.1f ms worst over %d frames" % [float(last - t0) / 1000.0 / maxf(n, 1), worst, n]


## The playground has only the foundation, which cannot be dug: builds a ruin-sized block of concrete 6 m off the player's
## spot (again each time, filling any dig before), stands the player 3.5 m from its face, and returns the spot to aim at.
func _stand_at_a_ruin() -> Vector3:
	city.world.build_box(Transform3D(Basis(), ground + Vector3(0, 20.0, -20.0)), Vector3(30, 20, 14), Mat.CONCRETE, true)
	await wait(2.0)
	player.global_position = ground + Vector3(0, 0.2, -2.5)
	player.velocity = Vector3.ZERO
	await wait(0.5)
	note("standing 3.5 m from a 60 x 40 x 28 m concrete block")
	return ground + Vector3(0, 1.8, -6.0)


func _play() -> void:
	var sp := player.sprayer
	player.global_position = ground + Vector3(0, 0.2, 0)
	await until(10.0, func() -> bool: return city.world.is_area_ready(city.foundation_aabb().grow(4.0), true))
	sp.relics.add(&"intake")
	sp.relics.add(&"intake")
	sp.relics.add(&"intake")
	sp.relics.add(&"intake")

	for want: float in [5.0, 15.0, 30.0]:
		while sp.dig_radius() < want:
			sp.relics.add(&"wide_bore")
		for i in 12:
			sp.relics.add(&"deep_tank")
		for i in 10: # the crater of the dig before pushes the face out of the base 4 m reach
			sp.relics.add(&"long_reach")
		sp.tank.held.clear()
		var wall := await _stand_at_a_ruin()
		await look_at(wall)
		var bodies_before := city.bodies.all().size()
		player.intent.siphon = true
		var timing := await _frame_times(2.0)
		player.intent.siphon = false
		note("dig radius %.1f m (%d wide_bore): %s; fragments %d -> %d; tank %d / %d" % [sp.dig_radius(),
			sp.relics.stacks_of(&"wide_bore"), timing, bodies_before, city.bodies.all().size(), sp.tank.total(), sp.tank.capacity])
		await wait(1.0)
		await shot("dig_%dm" % int(want))
		sp.relics.reset()
		for i in 4:
			sp.relics.add(&"intake")

	for i in 12:
		sp.relics.add(&"deep_tank")
	sp.tank.held.clear()
	sp.tank.fill(Mat.FOAM, {}, int(sp.tank.capacity * 0.6))
	sp.changed.emit()
	await wait(0.8)
	await shot("tank_12_stacks")
	note("12 deep_tank: capacity %d, held %d" % [sp.tank.capacity, sp.tank.total()])

	sp.relics.reset()
	sp.tank.held.clear()
	sp.tank.fill(Mat.FOAM, {}, 200)
	sp.tank.fill(Mat.CONCRETE, {}, 100)
	sp.changed.emit()
	await look_at(player.global_position + Vector3(0, 0, -8) + Vector3(0, -1.0, 0))
	player.intent.spray = true
	await wait(0.6)
	await shot("mixed_spray")
	player.intent.spray = false
	note("mixed spray onto the sea: foam %d, concrete %d left of 200 / 100" % [sp.tank.amount_of(Mat.FOAM), sp.tank.amount_of(Mat.CONCRETE)])

	sp.relics.add(&"wide_coat")
	sp.relics.add(&"mortar")
	await look_at(ground + Vector3(0, 3.0, -10.0))
	player.intent.spray = true
	await wait(0.8)
	await shot("wide_coat_mortar")
	player.intent.spray = false
	note("wide coat + mortar: last delivery wins, tank %d" % sp.tank.total())
