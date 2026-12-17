# tests/run.sh down
# Going down: down by water or fall, still down after 5 s, waking whole on the nearest dry footing.
extends TestLib

var c: CityWorld


func _run() -> void:
	c = await city()
	await wait(0.5)

	print("in the water")
	c.flood.level = 2.0
	var p := player(c, Vector3(16, 2.0, 0))
	await wait(0.5)
	p.hurt(100.0)
	await step(3)
	check(p.state == Player.DOWN, "down in the water")
	await wait(5.0)
	check(p.state == Player.DOWN, "still down after 5 s")
	p.wake() # what the timer does at 30 s
	check(p.state == Player.WALK and is_equal_approx(p.health, 100.0), "up again: whole")
	c.flood.level = 0.0
	p.queue_free()

	print("by day")
	p = player(c, Vector3(4, 2.1, 0))
	await wait(0.5)
	p.hurt(100.0)
	check(p.state == Player.DOWN, "down")
	p.wake()
	check(p.state == Player.WALK and p.global_position.y > c.flood.level + 0.5, "up again above the flood (%s)" % p.global_position.snappedf(0.1))
	check(p.global_position.distance_to(Vector3(4, 2.0, 0)) < 3.0, "near where it fell (%s)" % p.global_position.snappedf(0.1))
	p.queue_free()

	print("nothing to stand on")
	c.flood.level = 2.0
	p = player(c, Vector3(-200, 2.0, 0)) # open water: no footing within 60 m at seed 7
	await wait(3.0) # the ruins round it loaded
	var fell_at := p.global_position
	p.hurt(100.0)
	p.wake()
	check(p.state == Player.WALK and p.global_position.distance_to(fell_at) < 1.0, "with nowhere to stand, it wakes where it fell (%s, fell at %s)" % [p.global_position.snappedf(0.1), fell_at.snappedf(0.1)])
	c.flood.level = 0.0
	p.queue_free()

	print("no free climb")
	check(not c.generator.is_solid(Vector3(17.5, -0.5, 0)), "open water by the pillar")
	c.world.build_box(Transform3D(Basis(), Vector3(14, 5, 0)), Vector3(2, 8, 2), Mat.CONCRETE, true) # 13 m up, 1.5 m off
	await settle(c.world)
	p = player(c, Vector3(17.5, 0.0, 0))
	p.hurt(100.0)
	p.wake()
	check(p.global_position.y < 5.0, "it wakes on low footing, not on the roof of what it fell beside (%s)" % p.global_position.snappedf(0.1))
	p.queue_free()
	c.world.dig_box(Transform3D(Basis(), Vector3(14, 5, 0)), Vector3(2.5, 8.5, 2.5), 250, true)
	await settle(c.world)
