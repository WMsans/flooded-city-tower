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
	var on_raft := bonds.get_part_transform(slab).origin + Vector3(-0.9, 0.6, 0)
	await walk_to(ground + Vector3(7.0, 0, 0), 0.3)
	await grab(fan)
	await look_at(on_raft) # turns are relative to the camera: aim first, then turn the fan until it blows toward the shore
	for i in 8:
		if (-bonds.get_part_transform(fan).basis.z).dot(Vector3.RIGHT) > 0.9:
			break
		await rotate(&"right")
		await wait(0.2)
	await carry_to(on_raft + Vector3(0, 2.5, 0)) # over the water first: dragged down the foundation's wall, the fan jams and tumbles
	await carry_to(on_raft)
	await wait(0.3)
	await shot("preview-fan on raft")
	await glue()
	await drop()
	expect(bonds.get_parts(slab).has(fan), "the fan is glued to the raft")
	await shot("raft built")
	await turn_on(fan)
	var from := bonds.get_part_transform(slab).origin
	var island := bonds.body_of(slab)
	var d := DeviceTable.device(fan)
	for i in 12:
		await wait(0.5)
		note("t+%.1f on %s pos %s v %s mass %.0f fan axis %s can_push %s" % [i * 0.5, d.active, bonds.get_part_transform(slab).origin.snapped(Vector3.ONE * 0.01), island.linear_velocity.snapped(Vector3.ONE * 0.01), island.mass, (-bonds.get_part_transform(fan).basis.z).snapped(Vector3.ONE * 0.01), d.can_push()])
	await shot("after 6 s")
	var to := bonds.get_part_transform(slab).origin
	expect(Vector2(to.x - from.x, to.z - from.z).length() > 5.0, "the raft crossed the water (%.1f m)" % Vector2(to.x - from.x, to.z - from.z).length())
	expect(bonds.get_part_transform(slab).basis.y.normalized().y > 0.8, "and stayed flat")
