# tools/play/play.sh smoke
# The harness itself: boots the city with a player and the HUD, takes one screenshot, and checks it is the fixed size.
extends PlayLib


func _play() -> void:
	note("smoke: the playground boots")
	var path := await shot("start")
	expect(not (main.get_node(^"RunClock") as RunClock).running, "no night: the run clock is held")
	var img := Image.load_from_file(path)
	expect(img != null and img.get_size() == Vector2i(1280, 720), "the shot is 1280x720 (%s)" % (img.get_size() if img else "none"))
