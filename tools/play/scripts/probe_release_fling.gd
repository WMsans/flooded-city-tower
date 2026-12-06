# tools/play/play.sh probe_release_fling
# Let go of a block while the hand is still bringing it over (as an impatient player does): how fast does it leave?
extends PlayLib


func _play() -> void:
	var block := await spawn(&"block", ground + Vector3(-3, 0.6, -3))
	await walk_to(ground + Vector3(0, 0, 0), 0.5)
	await wait(1.0)
	await grab(block)
	note("aim 6 m to the side and let go a quarter second later")
	player.interaction.handle_action(&"scroll_up", true)
	player.interaction.handle_action(&"scroll_up", true)
	await look_at(ground + Vector3(4, 1.5, -4))
	await wait(0.25)
	var v := hand.body.linear_velocity.length() if hand.is_holding() else -1.0
	await drop()
	await step(1)
	var after := block.linear_velocity.length() if bonds.body_of(block) == null else bonds.body_of(block).linear_velocity.length()
	note("speed in the hand %.1f m/s, just after letting go %.1f m/s" % [v, after])
	var from := block.global_position
	await wait(2.0)
	await shot("2 s after letting go")
	expect(after < 3.0, "a released block does not fly off (%.1f m/s; moved %.1f m in 2 s)" % [after, block.global_position.distance_to(from)])
