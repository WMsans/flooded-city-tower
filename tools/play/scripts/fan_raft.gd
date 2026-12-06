# tools/play/play.sh fan_raft
# TotK's first build: a slab on the water, a fan on its back edge, switched on. The raft should cross the water.
extends PlayLib


func _play() -> void:
	var water := city.flood.level
	var slab := await spawn(&"slab", ground + Vector3(5, 0.5, 0))
	var fan := await spawn(&"fan", ground + Vector3(5, 0.6, 3))
	await walk_to(ground + Vector3(6.5, 0, 0), 0.5)
	note("carry the slab out over the water and let it go: it should float")
	await grab(slab)
	await carry_to(Vector3(10.5, water + 0.5, 0))
	await drop()
	await wait(2.0)
	await shot("raft afloat")
	var raft_y := bonds.get_part_transform(slab).origin.y
	expect(raft_y > water - 0.4, "the timber slab floats (y %.2f, water %.2f)" % [raft_y, water])
	note("the fan's thrust is along its -Z: turn it so the air blows back toward the shore (two turns right)")
	await attach(fan, bonds.get_part_transform(slab).origin + Vector3(-0.9, 0.6, 0), [&"right", &"right"], "fan on raft")
	expect(bonds.get_parts(slab).has(fan), "the fan is glued to the raft")
	await shot("raft built")
	await turn_on(fan)
	var from := bonds.get_part_transform(slab).origin
	await wait(6.0)
	await shot("after 6 s")
	var to := bonds.get_part_transform(slab).origin
	expect(Vector2(to.x - from.x, to.z - from.z).length() > 5.0, "the raft crossed the water (%.1f m)" % Vector2(to.x - from.x, to.z - from.z).length())
	expect(bonds.get_part_transform(slab).basis.y.normalized().y > 0.8, "and stayed flat")
