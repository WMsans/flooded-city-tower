# tests/run.sh core
# The Core: infinitely heavy to everything but the tower and terrain; secured when glued to anchored structure;
# lost, once, when drowned or destroyed.
extends TestLib

var c: CityWorld


func core_at(at: Vector3) -> TowerCore:
	var k: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	k.city = c
	_root.add_child(k)
	k.global_position = at
	return k


func device(on: RigidBody3D, d: TkDevice) -> TkDevice:
	on.add_child(d)
	return d


func moved(k: Node3D, from: Vector3) -> float:
	return k.global_position.distance_to(from)


func _run() -> void:
	c = await city()
	var k := core_at(Vector3(0, 3.0, 0))
	await wait(1.0)
	check(k.is_in_group(&"core") and k.has_meta(&"tk_unliftable") and k.mass >= 1000000.0, "an unliftable, heavy part in group core")
	check(absf(k.global_position.y - 2.6) < 0.1, "resting on the foundation (%.2f)" % k.global_position.y)
	check(not k.is_secured(), "loose")
	var at := k.global_position

	print("nothing lifts it")
	var raft := box(Vector3(4, 2.2, 0), 600.0, Vector3(3, 0.3, 3))
	var balloon := device(raft, Balloon.new()) as Balloon
	k.global_position = Vector3(4, 3.0, 0) # on the raft
	await wait(1.5)
	at = k.global_position
	balloon.active = true
	await wait(3.0)
	check(balloon.heat > 0.9, "a heated balloon (%.2f)" % balloon.heat)
	check(moved(k, at) < 0.05, "on a balloon raft, it stays put (%.3f m)" % moved(k, at))
	raft.queue_free()
	k.global_position = Vector3(0, 2.7, 0)
	await wait(0.5)
	var spring := box(Vector3(0, 2.25, 2.0), 1000.0, Vector3(1, 0.5, 1))
	device(spring, Spring.new()).launch = 1200.0
	k.global_position = Vector3(0, 3.2, 2.0)
	await wait(1.5)
	at = k.global_position
	await wait(1.0)
	check(moved(k, at) < 0.05, "a spring under it (%.3f m)" % moved(k, at))
	spring.queue_free()
	k.global_position = Vector3(0, 2.7, 0)
	await wait(1.0)
	at = k.global_position
	var rocket := box(Vector3(1.0, 2.7, 0), 300.0, Vector3(0.6, 0.6, 0.6))
	await wait(0.2)
	c.bonds.bond(k, rocket)
	device(rocket, Rocket.new()).active = true
	rocket.rotation = Vector3(PI / 2, 0, 0) # thrust up
	await wait(2.0)
	check(moved(k, at) < 0.05, "a rocket glued to it (%.3f m)" % moved(k, at))
	c.bonds.unbond(k)
	rocket.queue_free()
	await wait(0.5)
	at = k.global_position
	var bomb := box(at + Vector3(1.5, 0, 0), 300.0, Vector3(0.6, 0.6, 0.6))
	var b := device(bomb, TimeBomb.new()) as TimeBomb
	b.strength = 12000.0
	b.fuse_time = 0.1
	b.active = true
	await wait(1.0)
	check(moved(k, at) < 0.05, "a time bomb beside it (%.3f m)" % moved(k, at))
	at = k.global_position
	for i in 20:
		var crate := box(at + Vector3(4, 0.5, (i % 5) - 2), 50.0, Vector3(0.5, 0.5, 0.5))
		crate.linear_velocity = Vector3(-20, 0, 0)
		await step(2)
	await wait(1.5)
	check(moved(k, at) < 0.05, "20 crates thrown at it (%.3f m)" % moved(k, at))

	print("on the tower")
	var anchor := box(Vector3(-4, 4.25, 4), 500.0, Vector3(2, 0.5, 2)) # pinned in the air
	c.bonds.set_anchored(anchor, true)
	var arm := box(Vector3(-2, 4.25, 4), 500.0, Vector3(2, 0.5, 2)) # glued to its side: a cantilever
	var deck := box(Vector3(-2, 4.75, 4), 500.0, Vector3(2, 0.5, 2))
	await step(2)
	c.bonds.bond_all([[anchor, arm], [arm, deck]])
	var top := core_at(Vector3(-2, 5.65, 4))
	await wait(1.0)
	c.bonds.bond(deck, top)
	await step(2)
	check(top.is_secured(), "glued to anchored structure: secured")
	var held := top.global_position
	await wait(30.0)
	check(moved(top, held) < 0.01, "and it stays for 30 s (%.4f m)" % moved(top, held))
	c.bonds.unbond_pair(anchor, arm)
	await wait(1.5)
	check(not top.is_secured(), "cut loose: no longer secured")
	check(top.global_position.y < held.y - 1.5, "and it falls with the section (%.2f m)" % (held.y - top.global_position.y))

	print("lost")
	var losses := []
	k.lost.connect(func(why: StringName) -> void: losses.append(why))
	k.hurt(40.0)
	check(is_equal_approx(k.health, TowerCore.HEALTH - 40.0) and losses.is_empty(), "hurt but standing")
	k.hurt(TowerCore.HEALTH)
	k.hurt(10.0)
	await step(2)
	check(losses == [&"destroyed"], "all its health: destroyed, once (%s)" % [losses])
	var w := core_at(Vector3(4, 2.7, -4))
	var drowned := []
	w.lost.connect(func(why: StringName) -> void: drowned.append(why))
	await wait(0.5)
	c.flood.level = 2.5
	await wait(0.5)
	check(drowned.is_empty(), "water at its feet is not drowning")
	c.flood.level = 3.5
	await wait(0.5)
	c.flood.level = 4.0
	await wait(0.5)
	check(drowned == [&"drowned"], "centre under water: drowned, once (%s)" % [drowned])
	c.flood.level = 0.0
