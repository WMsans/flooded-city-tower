# tests/run.sh player
# The body: mantling, climbing what is not slick, swimming, drowning, falling, riding.
extends TestLib

var c: CityWorld


## A box of `material` standing on the foundation, its near face at z = `z`.
func wall(material: int, x: float, height: float, z := -2.0) -> void:
	c.world.build_box(Transform3D(Basis(), Vector3(x, 2.0 + height / 2.0, z - 1.0)), Vector3(1.5, height / 2.0, 1.0), material, true)


func fresh(at: Vector3) -> Player:
	var p := player(c, at)
	await step(10)
	return p


## The highest the player gets over `s` seconds, failing at once if it ever climbs.
func highest(p: Player, s: float) -> float:
	var top := p.global_position.y
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		top = maxf(top, p.global_position.y)
		if p.state == Player.CLIMB:
			return INF
		await physics_frame
	return top


func _run() -> void:
	c = await city()
	print("surfaces")
	wall(Mat.CONCRETE, -6.0, 1.5)
	wall(Mat.CONCRETE, -2.0, 2.0)
	wall(Mat.CONCRETE, 2.0, 6.0)
	wall(Mat.GLASS, 6.0, 6.0)
	wall(Mat.TIMBER, 6.0, 6.0, 6.0)
	await settle(c.world)
	var hit: Dictionary = c.world.raycast(Vector3(2, 4, 0), Vector3.BACK * -1.0, 4.0)
	var s := Surface.read(c, null, -1, hit.position)
	check(s.material == Mat.CONCRETE and not Surface.is_slick(s), "concrete is not slick")
	hit = c.world.raycast(Vector3(6, 4, 0), Vector3.FORWARD, 4.0)
	check(Surface.is_slick(Surface.read(c, null, -1, hit.position)), "glass is")
	check(Surface.is_slick({"material": Mat.ICE, "wetness": 0.0, "frost": 0.0}), "ice is")
	check(Surface.is_slick({"material": Mat.TIMBER, "wetness": 0.6, "frost": 0.0}), "wet timber is")
	check(not Surface.is_slick({"material": Mat.TIMBER, "wetness": 0.1, "frost": 0.0}), "dry timber is not")

	print("mantling")
	var p := await fresh(Vector3(-6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	check(await until(3.0, func() -> bool: return p.global_position.y > 3.4), "a 1.5 m ledge is mantled")
	p.queue_free()
	p = await fresh(Vector3(-2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	await wait(1.5)
	check(p.global_position.y < 2.5, "walking into a 2 m wall does not climb it")

	print("climbing")
	p.global_position = Vector3(2, 2.1, 1.0)
	p.intent = {"move": Vector2(0, -1), "jump": true}
	var y0 := p.global_position.y
	await wait(2.0)
	check(p.global_position.y - y0 >= 3.0, "concrete: 3 m in 2 s (%.1f)" % (p.global_position.y - y0))
	check(p.state == Player.CLIMB, "climbing")
	check(p.floor_collider() != null, "and hanging from the wall")
	check(await until(4.0, func() -> bool: return p.global_position.y > 7.9 and p.state == Player.WALK), "over the top")
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(0.5)
	var x1 := p.global_position.x
	p.intent = {"move": Vector2(1, -1), "jump": true}
	await wait(0.4)
	check(p.global_position.x - x1 > 0.3, "right on a wall moves right (%.2f)" % (p.global_position.x - x1))
	p.queue_free()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(0.5)
	p.rotate_y(PI) # back turned to the wall: right must still be right
	x1 = p.global_position.x
	p.intent = {"move": Vector2(1, -1), "jump": true}
	await wait(0.4)
	check(x1 - p.global_position.x > 0.3, "with the back to the wall, right is still right (%.2f)" % (x1 - p.global_position.x))
	p.queue_free()
	p = await fresh(Vector3(6, 2.1, 1.0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	var top := await highest(p, 3.0)
	check(top < 4.0, "glass cannot be climbed: no higher than a hop (%.1f)" % top)
	p.queue_free()
	var wet := Vector3(6, 4, 5.0)
	c.world.add_element_box(Transform3D(Basis(), wet), Vector3(2, 3, 1.2), {"wetness": 1.0}, 5.0)
	await wait(0.5)
	p = await fresh(Vector3(6, 2.1, 6.6))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	top = await highest(p, 3.0)
	check(top < 4.0, "nor wet timber (%.1f)" % top)
	p.queue_free()
	var hands := HandStub.new()
	p = await fresh(Vector3(2, 2.1, 1.0))
	p.hand = hands
	hands.holding = true
	check(not p.hands_free(), "hands are full while the hand holds")
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(0.6)
	check(not hands.holding, "climbing lets go of what was held")
	p.queue_free()
	hands.free()

	print("a moving wall")
	var slab := box(Vector3(0, 5, 6), 1000.0, Vector3(4, 6, 1))
	slab.gravity_scale = 0.0
	p = await fresh(Vector3(0, 2.1, 7.2))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await wait(1.0)
	var x0 := p.global_position.x
	for i in 60:
		slab.linear_velocity = Vector3(2, 0, 0)
		await physics_frame
	check(p.global_position.x - x0 > 1.5, "a climber rides a wall moving at 2 m/s (%.1f m)" % (p.global_position.x - x0))
	slab.queue_free()
	p.queue_free()

	print("riding")
	var raft := box(Vector3(0, 2.6, 0), 2000.0, Vector3(4, 0.4, 4))
	await wait(0.5)
	p = await fresh(Vector3(0, 3.1, 0))
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(0.5)
	var px := p.global_position.x
	for i in 60:
		raft.linear_velocity = Vector3(2, raft.linear_velocity.y, 0)
		await physics_frame
	check(p.global_position.x - px > 1.5, "a player standing on a moving part is carried (%.1f m)" % (p.global_position.x - px))
	check(p.floor_collider() == raft, "and stands on it")
	raft.queue_free()
	p.queue_free()

	print("water")
	c.flood.level = 2.0
	p = await fresh(Vector3(14, 2.0, 0))
	await wait(1.0)
	check(p.state == Player.SWIM, "in deep water the body swims")
	check(p.camera.global_position.y > 2.0, "head above water")
	p.intent = {"move": Vector2.ZERO, "jump": false, "dive": true}
	await wait(1.5)
	check(p.camera.global_position.y < 1.0, "dive goes under")
	await wait(8.0)
	check(is_equal_approx(p.health, 100.0), "no harm for the first 10 s")
	await wait(3.0)
	check(p.health < 100.0, "then drowning (%.0f)" % p.health)
	p.queue_free()
	c.flood.level = 0.0

	print("falls")
	for fall: Array in [[3.0, false], [6.75, true]]:
		p = await fresh(Vector3(-6, 2.0 + fall[0] + 0.05, 6))
		await wait(1.5)
		check((p.health < 100.0) == fall[1], "falling %.1f m %s" % [fall[0], "hurts" if fall[1] else "is free"])
		p.queue_free()
	p = await fresh(Vector3(14, 8.0, 0))
	c.flood.level = 2.0
	await wait(2.0)
	check(is_equal_approx(p.health, 100.0), "falling 6 m into 2 m of water is free")
	c.flood.level = 0.0


class HandStub:
	extends Node
	var holding := false

	func is_holding() -> bool:
		return holding

	func release() -> void:
		holding = false
