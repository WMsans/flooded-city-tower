# tests/run.sh swarm
# The swarm's night: 40 to 160 in three swells, never more than 40 alive, out of the water nearest a player (beneath
# a raft), never inside a ruin, gone again at dawn; and what hurts them that is not a blow: fire and charge.
extends TestLib

var c: CityWorld


func _run() -> void:
	c = await city()
	var bait := player(c, Vector3(0, 2.1, 0)) # stands still on the foundation: what the swarm comes for
	bait.active = false

	print("the plan of a night")
	var plan := Swarm.schedule(150.0, 7, 160)
	check(plan.size() == 160, "160 of them on the last night (%d)" % plan.size())
	check(Swarm.schedule(150.0, 7, 70).size() == 70, "night 2 brings 70")
	check(Swarm.TOTALS == [40, 70, 100, 130, 160], "40, 70, 100, 130, 160")
	check(plan.all(func(t: float) -> bool: return t >= 0.0 and t <= 150.0), "within the night")
	var swells := [0, 0, 0]
	for t in plan:
		swells[mini(int(t / 50.0), 2)] += 1
	check(swells.all(func(n: int) -> bool: return n > 30), "three swells (%s)" % [swells])
	check(Swarm.schedule(150.0, 7, 160) == plan and Swarm.schedule(150.0, 8, 160) != plan, "a seed's night is its own")

	var kinds := func(night: int) -> Dictionary:
		var out := {&"climber": 0, &"chewer": 0, &"swimmer": 0}
		for kind in Swarm.roster(7, night):
			out[kind] += 1
		return out
	check(kinds.call(1) == {&"climber": 40, &"chewer": 0, &"swimmer": 0}, "night 1 is all climbers (%s)" % [kinds.call(1)])
	check(kinds.call(3) == {&"climber": 80, &"chewer": 10, &"swimmer": 10}, "night 3 has 10 chewers and 10 swimmers (%s)" % [kinds.call(3)])
	check(Swarm.roster(7, 3) == Swarm.roster(7, 3) and Swarm.roster(7, 3) != Swarm.roster(8, 3), "in a seed's own order")

	var swarm: Swarm = load("res://game/mutants/swarm.gd").new()
	swarm.city = c
	c.add_child(swarm)

	print("on a ruin")
	var ok := true
	for i in 10:
		var at := swarm.rise_point(bait)
		ok = ok and at.y < c.flood.level + 0.5 and Vector2(at.x, at.z).length() <= 8.0 * sqrt(2.0) + 3.0 and not c.generator.is_solid(at)
	check(ok, "at the pad's waterline")

	print("under a raft")
	c.world.build_box(Transform3D(Basis(), Vector3(-30, 12, 30)), Vector3(1.75, 0.5, 1.75), Mat.TIMBER, true)
	await settle(c.world)
	var raft := c.bodies.tear_box(Transform3D(Basis(), Vector3(-30, 12, 30)), Vector3(1.5, 0.25, 1.5), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(-30, 12, 30)), Vector3(2, 1, 2), 250, true)
	raft.global_position = Vector3(60, 0.5, 0)
	await wait(2.0)
	var rafter := player(c, raft.global_position + Vector3(0, 1.0, 0))
	rafter.active = false
	await wait(1.0)
	ok = true
	for i in 10:
		var at := swarm.rise_point(rafter)
		ok = ok and Vector2(at.x - rafter.global_position.x, at.z - rafter.global_position.z).length() <= 3.0 and is_equal_approx(at.y, c.flood.level - 1.5)
	check(ok, "climbers come up beneath the raft")
	rafter.queue_free()
	raft.queue_free()
	await step(2)

	print("a short night")
	swarm.night = 20.0
	swarm.alive_cap = 12
	swarm.begin(2)
	var most := [0]
	var inside := [0]
	var seen := {}
	await until(22.0, func() -> bool:
		most[0] = maxi(most[0], swarm.alive())
		for m: Mutant in get_nodes_in_group(&"mutant"):
			seen[&"swimmer" if m is Swimmer else (m as Climber).role] = true
			if m.inside_geometry():
				inside[0] += 1
		return false)
	check(swarm.spawned > 0 and most[0] <= 12, "spawned %d, never more than 12 alive (%d)" % [swarm.spawned, most[0]])
	check(inside[0] == 0, "never inside a ruin (%d)" % inside[0])
	check(seen.size() == 3, "climbers, chewers and swimmers among them (%s)" % [seen.keys()])
	bait.state = Player.DEAD
	swarm.begin(5)
	await wait(6.0) # into the first swell
	check(swarm.spawned == 0, "with nobody up, none come (%d)" % swarm.spawned)
	bait.state = Player.WALK
	swarm.retreat()
	check(await until(20.0, func() -> bool: return swarm.alive() == 0), "at dawn they are gone within 20 s (%d left)" % swarm.alive())

	print("fire and charge")
	var floor := Vector3(-4, 2.0, 4)
	c.world.build_box(Transform3D(Basis(), floor + Vector3(0, 0.5, 0)), Vector3(1.5, 0.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(floor + Vector3(0, 0.9, 0), 1.5, {"temperature": 600.0, "fire_strength": 1.0}, 4.0, 8.0)
	await until(5.0, func() -> bool: return c.world.get_chemistry(floor + Vector3(0, 0.75, 0)).burning)
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = floor + Vector3(0, 1.65, 0)
	k.wet = false
	check(await until(6.0, func() -> bool: return k.health < Climber.HEALTH), "fire burns a dry climber (%.0f)" % k.health)
	var wet: Climber = load("res://game/mutants/climber.tscn").instantiate()
	wet.city = c
	wet.idle = true
	_root.add_child(wet)
	wet.global_position = floor + Vector3(3, 0.6, 0)
	await wait(0.5)
	check(wet.wet, "climbers come wet")
	c.world.add_element_sphere(wet.global_position + Vector3(0, -0.5, 0), 1.5, {"charge": 1.0}, 0.5, 10.0)
	check(await until(2.0, func() -> bool: return wet.mode == Climber.STUNNED), "a charge stuns a wet one")
	k.queue_free()
	wet.queue_free()

	print("by a wall, and by what was built")
	var wall := Vector3(40, 0, -20)
	check(not c.generator.is_solid(wall + Vector3(3, 0, 0)), "open water by the wall")
	c.world.build_box(Transform3D(Basis(), wall), Vector3(2, 6, 2), Mat.CONCRETE, true)
	await settle(c.world)
	var hugger := player(c, wall + Vector3(2.4, 1.0, 0)) # against the face: nothing under its centre
	hugger.active = false
	ok = true
	for i in 20:
		var at := swarm.rise_point(hugger)
		ok = ok and c.world.get_density(at) == 0.0 and not c.generator.is_solid(at)
	check(ok, "for a player against a wall they come up in the open")
	hugger.queue_free()
	c.world.build_box(Transform3D(Basis(), Vector3.ZERO), Vector3(14, 1, 14), Mat.CONCRETE, true) # an apron at the waterline
	await settle(c.world)
	ok = true
	for i in 10:
		ok = ok and c.world.get_density(swarm.rise_point(bait)) == 0.0
	check(ok, "not inside an apron sprayed round the ruin")

	print("a perch 60 m above the water")
	swarm.retreat()
	await until(20.0, func() -> bool: return swarm.alive() == 0)
	var foot := Vector3(70, 0, 0) # 70 m from the test's viewer: no collision down there but what the mutants bring
	check(not c.generator.is_solid(foot + Vector3(4, -1, 0)), "open water at the perch's foot")
	c.world.build_box(Transform3D(Basis(), foot + Vector3(0, 25, 0)), Vector3(2, 35, 2), Mat.CONCRETE, true) # to y 60
	await settle(c.world)
	var percher := player(c, foot + Vector3(0, 60.1, 0))
	percher.active = false
	bait.state = Player.DEAD # the perch is the only one to come for
	await wait(1.0)
	check(percher.global_position.y - c.flood.level > 55.0, "%.0f m above the water" % (percher.global_position.y - c.flood.level))
	swarm.alive_cap = 12
	swarm.begin(1)
	check(await until(90.0, func() -> bool: return percher.health < 100.0),
		"they get up to them within 90 s (%d alive, highest at %.1f)" % [swarm.alive(), _highest()])
	swarm.retreat()
	percher.queue_free()

	print("the roof of seed 7's tallest ruin, 205 m up")
	await until(20.0, func() -> bool: return swarm.alive() == 0)
	var roof := Vector3(121, 205, -351) # a ruin about 205 m up (seed 7)
	var top := player(c, roof + Vector3(0, 1, 0))
	top.active = false
	await until(90.0, func() -> bool: return c.world.is_area_ready(AABB(roof - Vector3(8, 6, 8), Vector3(16, 12, 16)), true))
	top.global_position = roof + Vector3(0, 0.5, 0)
	await wait(2.0)
	swarm.night = 150.0
	swarm.alive_cap = 40
	swarm.begin(1)
	check(await until(150.0, func() -> bool: return top.health < 100.0),
		"a night's first swarm gets up to them (%d alive, highest at %.1f)" % [swarm.alive(), _highest()])
	swarm.retreat()
	bait.state = Player.WALK
	top.queue_free()


func _highest() -> float:
	var y := -INF
	for m: Mutant in get_nodes_in_group(&"mutant"):
		y = maxf(y, m.global_position.y)
	return y
