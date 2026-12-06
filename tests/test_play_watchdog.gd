# tests/run.sh play_watchdog
# The playground's watchdog (tools/play/watchdog.gd) flags what a player would call broken, once per part and kind,
# and leaves calm things alone.
extends TestLib

const Watchdog := preload("res://tools/play/watchdog.gd")


func _run() -> void:
	var bonds := BondServer.new()
	_root.add_child(bonds)
	var w: Node = Watchdog.new()
	w.bonds = bonds
	_root.add_child(w)
	var got := []
	w.flagged.connect(func(kind: StringName, part: Node, _detail: String) -> void: got.append([kind, part]))

	var fast := _kept(box(Vector3(0, 10, 0)))
	fast.gravity_scale = 0.0
	fast.linear_velocity = Vector3(100, 0, 0)
	var sunk := _kept(box(Vector3(20, -60, 0)))
	var a := _kept(box(Vector3(40, 10, 0)))
	var b := _kept(box(Vector3(41, 10, 0)))
	bonds.bond(a, b)
	bonds.set_anchored(a, true)
	var shaky := _kept(box(Vector3(60, 10, 0)))
	shaky.gravity_scale = 0.0
	var calm := _kept(box(Vector3(80, 10, 0)))
	calm.gravity_scale = 0.0
	await step(5)
	a.global_position += Vector3(0, 0.2, 0) # the part's node no longer where its assembly says it is

	for i in 40: # shaky reverses every frame
		shaky.linear_velocity = Vector3(2.0 if i % 2 == 0 else -2.0, 0, 0)
		a.global_position = bonds.get_part_transform(a).origin + Vector3(0, 0.2, 0) # and it stays off: one frame of it is only a glue's snap
		await physics_frame

	check(_has(got, &"speed", fast), "a part at 100 m/s is flagged: speed")
	check(_has(got, &"fell", sunk), "a part below y -50 is flagged: fell")
	check(_has(got, &"drift", a), "a welded part's node away from its assembly is flagged: drift")
	check(_has(got, &"jitter", shaky), "a part reversing every frame is flagged: jitter")
	check(not got.any(func(g: Array) -> bool: return g[1] == calm), "a calm part is not flagged")
	check(got.filter(func(g: Array) -> bool: return g[0] == &"speed" and g[1] == fast).size() == 1, "once per part and kind")
	check(w.flags.size() == got.size(), "every flag is kept in flags (%d)" % w.flags.size())


func _kept(b: RigidBody3D) -> RigidBody3D:
	b.add_to_group(&"kept")
	return b


static func _has(got: Array, kind: StringName, part: Node) -> bool:
	return got.any(func(g: Array) -> bool: return g[0] == kind and g[1] == part)
