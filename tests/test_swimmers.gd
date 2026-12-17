# tests/run.sh swimmers
# Swimmers: never up a wall, they drag a swimmer under and haul down a raft with someone on it, and are hurt,
# knocked, stunned and killed like a climber.
extends TestLib

var c: CityWorld


func swimmer(at: Vector3) -> Swimmer:
	var k: Swimmer = load("res://game/mutants/swimmer.tscn").instantiate()
	k.city = c
	_root.add_child(k)
	k.global_position = at
	return k


## Where `b` rides: its highest over 3 s, as a sleeping hull dips 0.12 m of its own accord now and then.
func rides(b: RigidBody3D) -> float:
	var top := [-INF]
	await until(3.0, func() -> bool:
		top[0] = maxf(top[0], b.global_position.y)
		return false)
	return top[0]


func _run() -> void:
	c = await city()

	print("a swimming player")
	var p := player(c, Vector3(24, -1.2, 0))
	await wait(1.5)
	var floated := p.global_position.y
	var k := swimmer(Vector3(30, -1.5, 0))
	var low := [floated]
	check(await until(8.0, func() -> bool:
		low[0] = minf(low[0], p.global_position.y)
		return low[0] < floated - 3.0), "it grabs them and drags them down (%.1f m)" % (floated - low[0]))
	check(p.health < 100.0, "biting (%.0f)" % p.health)
	check(await until(5.0, func() -> bool: return p.global_position.y > low[0] + 1.0), "then lets go (%.1f)" % p.global_position.y)

	print("knocked and stunned")
	k.queue_free()
	p.global_position = Vector3(24, -1.2, 0)
	await wait(1.0)
	k = swimmer(Vector3(25, -1.2, 0))
	await wait(1.0)
	k.chem.add(&"charged", 1.0)
	check(await until(1.0, func() -> bool: return k.mode == Mutant.STUNNED), "charge stuns it in the water")
	var y := p.global_position.y
	await wait(1.0)
	check(p.global_position.y > y - 0.3, "and it drags no more (%.1f to %.1f)" % [y, p.global_position.y])
	k.knock()
	check(k.mode == Mutant.LOOSE, "a knock shakes it loose")
	k.queue_free()

	print("fog")
	p.global_position = Vector3(24, -1.2, 0)
	await wait(1.0)
	Sight.reach = 4.0
	k = swimmer(Vector3(34, -1.5, 0))
	await wait(2.0)
	check(k.global_position.distance_to(Vector3(34, -1.5, 0)) < 1.5, "one that cannot see them stays where it is (%s)" % k.global_position.snappedf(0.1))
	Sight.reach = INF
	k.queue_free()
	p.queue_free()

	print("never up a wall")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 2, -30)), Vector3(3, 6, 3), Mat.CONCRETE, true)
	await settle(c.world)
	p = player(c, Vector3(0, 8.1, -30))
	p.active = false
	k = swimmer(Vector3(0, -1.5, -22))
	var high := [-INF]
	await until(5.0, func() -> bool:
		high[0] = maxf(high[0], k.global_position.y)
		return false)
	check(high[0] < c.flood.level and p.health == 100.0, "it stays in the water (%.1f)" % high[0])
	k.queue_free()
	p.queue_free()

	print("a raft")
	var spot := Vector3(-30, 12, 30)
	c.world.build_box(Transform3D(Basis(), spot), Vector3(0.5, 0.25, 0.5), Mat.TIMBER, true) # 4000 N sinks a metre square by 0.4 m
	await settle(c.world)
	var raft := c.bodies.tear_box(Transform3D(Basis(), spot), Vector3(0.5, 0.25, 0.5), 250)
	c.world.dig_box(Transform3D(Basis(), spot), Vector3(1, 1, 1), 250, true)
	raft.global_position = Vector3(40, 0, 20)
	await wait(3.0)
	p = player(c, raft.global_position + Vector3(0, 0.8, 0))
	await wait(3.0)
	check(p.floor_collider() == raft, "a player stands on it")
	var was := raft.global_position.y
	k = swimmer(Vector3(46, -2.5, 20))
	var sank := [0.0]
	check(await until(8.0, func() -> bool:
		sank[0] = maxf(sank[0], was - raft.global_position.y)
		return sank[0] >= 0.2), "it gets under and hauls it down 0.2 m (%.2f)" % sank[0])

	print("a slick underside")
	var mesh := raft.get_node(^"VoxelMesh") as MeshInstance3D
	var bottom := raft.global_transform * mesh.get_aabb()
	var f := c.bodies.fragment_of(raft)
	f.paint_sphere(Vector3(bottom.get_center().x, bottom.position.y, bottom.get_center().z), 1.0, Mat.ICE, 0.3)
	await wait(4.0)
	bottom = raft.global_transform * mesh.get_aabb()
	check(k.global_position.y < bottom.position.y - 1.0, "coated while it hangs there, it lets go (%.2f under %.2f)" % [k.global_position.y, bottom.position.y])
	var held := await rides(raft)
	k.queue_free()
	var free := await rides(raft)
	check(absf(free - held) < 0.05, "and was not pulling (%.2f, %.2f without it)" % [held, free])
	k = swimmer(Vector3(46, -2.5, 20))
	await wait(4.0)
	var under := await rides(raft)
	check(free - under < 0.1, "nor can another latch on (%.2f m)" % (free - under))

	print("dead")
	for n in c.debris.get_children():
		n.free()
	k.hurt(Swimmer.HEALTH, &"spray")
	check(k.mode == Mutant.DEAD, "it dies")
	await wait(0.2)
	check(c.debris.get_child_count() == 3, "leaving 3 shards (%d)" % c.debris.get_child_count())
	var id := k.get_instance_id()
	check(await until(8.0, func() -> bool: return not is_instance_id_valid(id)), "and is gone")
