# tests/run.sh play_watchdog
# The playground's watchdog (tools/play/watchdog.gd) flags what a player would call broken, once per body and kind,
# and leaves calm things alone.
extends TestLib

const Watchdog := preload("res://tools/play/watchdog.gd")


func _run() -> void:
	var w: Node = Watchdog.new()
	_root.add_child(w)
	var got := []
	w.flagged.connect(func(kind: StringName, part: Node, _detail: String) -> void: got.append([kind, part]))

	var fast := _kept(box(Vector3(0, 10, 0)))
	fast.gravity_scale = 0.0
	fast.linear_velocity = Vector3(100, 0, 0)
	var sunk := _kept(box(Vector3(20, -60, 0)))
	var shaky := _kept(box(Vector3(60, 10, 0)))
	shaky.gravity_scale = 0.0
	var calm := _kept(box(Vector3(80, 10, 0)))
	calm.gravity_scale = 0.0
	await step(5)

	for i in 40: # shaky reverses every frame
		shaky.linear_velocity = Vector3(2.0 if i % 2 == 0 else -2.0, 0, 0)
		await physics_frame

	check(_has(got, &"speed", fast), "a part at 100 m/s is flagged: speed")
	check(_has(got, &"fell", sunk), "a part below y -50 is flagged: fell")
	check(_has(got, &"jitter", shaky), "a part reversing every frame is flagged: jitter")
	check(not got.any(func(g: Array) -> bool: return g[1] == calm), "a calm part is not flagged")
	check(got.filter(func(g: Array) -> bool: return g[0] == &"speed" and g[1] == fast).size() == 1, "once per part and kind")
	check(w.flags.size() == got.size(), "every flag is kept in flags (%d)" % w.flags.size())


func _kept(b: RigidBody3D) -> RigidBody3D:
	b.add_to_group(&"kept")
	return b


static func _has(got: Array, kind: StringName, part: Node) -> bool:
	return got.any(func(g: Array) -> bool: return g[0] == kind and g[1] == part)
