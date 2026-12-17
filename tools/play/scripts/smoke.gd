# tools/play/play.sh smoke
# The harness itself and the sprayer on screen: boots on the wreck with the HUD, takes a shot of the start, fills the
# tank from the sea and sprays it back through the real sprayer, with a shot of each.
extends PlayLib


func _play() -> void:
	note("smoke: the playground boots")
	var path := await shot("start")
	expect(not (main.get_node(^"RunClock") as RunClock).running, "no night: the run clock is held")
	var img := Image.load_from_file(path)
	expect(img != null and img.get_size() == Vector2i(1280, 720), "the shot is 1280x720 (%s)" % (img.get_size() if img else "none"))

	var sea := player.global_position + Vector3(0, 0, -2.5) # past the deck's edge, within the base reach
	sea.y = city.flood.level
	await look_at(sea)
	player.intent.siphon = true
	await wait(3.0)
	player.intent.siphon = false
	var tank := player.sprayer.active_chamber()
	expect(tank.material == Mat.WATER and tank.amount > 10, "siphons the sea (%d of material %d)" % [tank.amount, tank.material])
	await shot("full")

	await look_at(player.global_position + Vector3(0, 0.5, -8))
	var held := tank.amount
	player.intent.spray = true
	await wait(0.5)
	await shot("spraying")
	player.intent.spray = false
	expect(tank.amount < held, "and sprays it back (%d left of %d)" % [tank.amount, held])
