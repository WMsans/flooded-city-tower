# tests/run.sh swarm
# The swarm's night: 160 in three swells, never more than 40 alive, at most 90 a minute, gone again at dawn; and
# what hurts them that is not a blow: fire and charge.
extends TestLib

var c: CityWorld


func _run() -> void:
	c = await city()
	var core: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	c.parts.add_child(core)
	core.global_position = Vector3(0, 2.7, 0)

	print("the plan of a night")
	var plan := Swarm.schedule(180.0, 7)
	check(plan.size() == Swarm.TOTAL, "%d of them (%d)" % [Swarm.TOTAL, plan.size()])
	check(plan.all(func(t: float) -> bool: return t >= 0.0 and t <= 180.0), "within the night")
	var worst := 0
	for i in plan.size():
		var n := plan.filter(func(t: float) -> bool: return t >= plan[i] and t < plan[i] + 60.0).size()
		worst = maxi(worst, n)
	check(worst <= 90, "at most 90 in any minute (%d)" % worst)
	var swells := [0, 0, 0]
	for t in plan:
		swells[mini(int(t / 60.0), 2)] += 1
	check(swells.all(func(n: int) -> bool: return n > 30), "three swells (%s)" % [swells])
	check(Swarm.schedule(180.0, 7) == plan and Swarm.schedule(180.0, 8) != plan, "a seed's night is its own")

	print("a short night")
	var swarm: Swarm = load("res://game/mutants/swarm.gd").new()
	swarm.city = c
	swarm.night = 20.0
	swarm.alive_cap = 12
	c.add_child(swarm)
	swarm.begin()
	var most := [0]
	await until(22.0, func() -> bool:
		most[0] = maxi(most[0], swarm.alive())
		return false)
	check(swarm.spawned > 0 and most[0] <= 12, "spawned %d, never more than 12 alive (%d)" % [swarm.spawned, most[0]])
	check(get_nodes_in_group(&"mutant").all(func(m: Node3D) -> bool: return m.global_position.distance_to(core.global_position) > 20.0 or m.global_position.y > -1.0), "out of the water round the Core")
	swarm.retreat()
	check(await until(20.0, func() -> bool: return swarm.alive() == 0), "at dawn they are gone within 20 s (%d left)" % swarm.alive())

	print("fire and charge")
	var floor := Vector3(-4, 2.0, 4)
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = floor + Vector3(0, 0.6, 0)
	k.wet = false
	await wait(0.5)
	var flame: RigidBody3D = DeviceTable.scene(&"flame").instantiate()
	c.parts.add_child(flame)
	flame.global_transform = Transform3D(Basis(), floor + Vector3(0, 0.6, 2.5)) # facing -Z, at the climber
	flame.freeze = true
	DeviceTable.device(flame).active = true
	check(await until(6.0, func() -> bool: return k.health < Climber.HEALTH), "a flame cone burns a dry climber (%.0f)" % k.health)
	DeviceTable.device(flame).active = false
	var wet: Climber = load("res://game/mutants/climber.tscn").instantiate()
	wet.city = c
	wet.idle = true
	_root.add_child(wet)
	wet.global_position = floor + Vector3(3, 0.6, 0)
	await wait(0.5)
	check(wet.wet, "climbers come wet")
	var shock: RigidBody3D = DeviceTable.scene(&"shock").instantiate()
	c.parts.add_child(shock)
	shock.global_position = wet.global_position + Vector3(0, 0, 1.5)
	shock.freeze = true
	DeviceTable.device(shock).active = true
	check(await until(2.0, func() -> bool: return wet.mode == Climber.STUNNED), "a shock pulse stuns a wet one")
	DeviceTable.device(shock).active = false
	shock.queue_free()
