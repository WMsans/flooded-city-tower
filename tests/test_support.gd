# tests/run.sh support
# What holds a player or the Core up: every loose body under them, and whether they stand on anchored structure.
extends TestLib

var c: CityWorld


func plank(at: Vector3, size := Vector3(3, 0.3, 3), mass := 200.0) -> RigidBody3D:
	var b := box(at, mass, size)
	return b


func settle_bodies() -> void:
	await wait(1.2)


func _run() -> void:
	c = await city()
	var bonds := c.bonds

	print("a player on loose things")
	var p_plank := plank(Vector3(0, 2.4, 0))
	await settle_bodies()
	var p := player(c, Vector3(0, 2.9, 0))
	await settle_bodies()
	var ch := Support.chain(p, bonds)
	check(ch.has(p_plank) and ch.size() == 1, "on a plank: the plank (%d)" % ch.size())
	p.queue_free()
	p_plank.queue_free()

	var raft := plank(Vector3(5, 2.3, 5), Vector3(4, 0.4, 4), 800.0)
	var crate := plank(Vector3(5, 3.0, 5), Vector3(1, 1, 1), 100.0)
	var top := plank(Vector3(5, 3.7, 5), Vector3(2.5, 0.3, 2.5), 50.0)
	await settle_bodies()
	p = player(c, Vector3(5, 4.2, 5))
	await settle_bodies()
	ch = Support.chain(p, bonds)
	check(ch.has(top) and ch.has(crate) and ch.has(raft), "plank on a crate on a raft: all three (%d)" % ch.size())
	var loose := plank(Vector3(6.6, 2.9, 6.6), Vector3(0.6, 0.6, 0.6), 20.0)
	await settle_bodies()
	check(not Support.chain(p, bonds).has(loose), "a crate lying beside the player on the raft is not holding the player up")
	p.queue_free()
	for b in [raft, crate, top, loose]:
		b.queue_free()

	print("anchored and terrain")
	var slab := plank(Vector3(-5, 2.3, -5), Vector3(4, 0.4, 4), 800.0)
	await settle_bodies()
	bonds.set_anchored(slab, true)
	var on := plank(Vector3(-5, 2.8, -5), Vector3(2, 0.3, 2), 50.0)
	await settle_bodies()
	p = player(c, Vector3(-5, 3.3, -5))
	await settle_bodies()
	ch = Support.chain(p, bonds)
	check(ch.has(on) and not ch.has(slab), "stops at anchored structure (%d)" % ch.size())
	check(Support.anchored_footing(p, c) == false, "a loose plank on an anchored slab is not footing")
	p.global_position = Vector3(-6.5, 2.75, -6.5)
	await settle_bodies()
	check(Support.anchored_footing(p, c), "the anchored slab is")
	on.queue_free()
	p.global_position = Vector3(-2, 2.1, 6)
	await settle_bodies()
	check(Support.chain(p, bonds).is_empty(), "on the foundation: nothing")
	check(Support.anchored_footing(p, c), "and the foundation is footing")

	print("welds and hinges")
	var a := plank(Vector3(3, 2.3, -5), Vector3(2, 0.4, 2), 100.0)
	var b := plank(Vector3(5, 2.3, -5), Vector3(2, 0.4, 2), 100.0)
	await settle_bodies()
	bonds.bond(a, b)
	p.global_position = Vector3(5, 2.8, -5)
	await settle_bodies()
	ch = Support.chain(p, bonds)
	check(ch.has(bonds.body_of(b)), "the body under the player")
	check(ch.size() >= 1 and ch.has(bonds.body_of(a)), "and everything welded to it")
	var hub := plank(Vector3(3, 2.3, -7.2), Vector3(1, 0.4, 1), 20.0)
	hub.add_child(load("res://tests/hub_joint.gd").new())
	await step(2)
	bonds.bond(hub, a)
	await settle_bodies()
	check(Support.chain(p, bonds).has(hub), "and a hinged hub (%s)" % bonds.is_hub(hub))
	p.global_position = Vector3(14, 2.0, 0)
	c.flood.level = 2.0
	await settle_bodies()
	check(not Support.anchored_footing(p, c), "swimming is not footing")
	c.flood.level = 0.0

	print("a rigid body")
	var under := plank(Vector3(-5, 2.3, 5), Vector3(3, 0.4, 3), 300.0)
	var core := plank(Vector3(-5, 3.2, 5), Vector3(1.2, 1.2, 1.2), 1000.0)
	await settle_bodies()
	check(Support.chain(core, bonds).has(under), "a body's chain starts under the body itself")
	check(Support.below(core, bonds) == [under], "below() is the bodies it rests on")

	print("voxel terrain above foundation")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 6.0, 0)), Vector3(1.5, 2.0, 1.5), Mat.CONCRETE, true)
	await settle(c.world)
	p.global_position = Vector3(0, 8.2, 0)
	p.velocity = Vector3.ZERO
	await settle_bodies()
	check(Support.anchored_footing(p, c) == true, "voxel terrain well above foundation is footing")
