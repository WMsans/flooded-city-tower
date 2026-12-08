# tests/run.sh down
# Going down: what is carried drops where you fell, once; what is held is let go; a stick loses its pilot; thirty
# seconds later you wake, whole, with empty hands, on the nearest dry footing.
extends TestLib

var c: CityWorld


func items() -> Array:
	return c.parts.get_children().filter(func(n: Node) -> bool: return n.has_meta(&"device"))


func _inventory_empty(inv: Inventory) -> bool:
	return inv.hand_slots.all(func(s: Variant) -> bool: return s == null) \
		and inv.pack_slots.all(func(s: Variant) -> bool: return s == null) \
		and inv.pouch_total() == 0


func _run() -> void:
	c = await city()
	await wait(0.5)

	print("in the water")
	c.flood.level = 2.0
	var p := player(c, Vector3(16, 2.0, 0))
	await wait(0.5)
	var slots := [&"hand", &"pack"]
	var names: Array[StringName] = [&"fan", &"spring"]
	for i in names.size():
		var d: RigidBody3D = DeviceTable.scene(names[i]).instantiate()
		c.parts.add_child(d)
		check(p.inventory.stow_item(d, slots[i]), "carrying a %s in %s" % [names[i], slots[i]])
	var fell_at := p.global_position
	p.hurt(100.0)
	await step(3)
	check(p.state == Player.DOWN and not p.is_in_group(&"tk_rider"), "down, and riding nothing")
	var dropped := items()
	check(dropped.size() == 2 and _inventory_empty(p.inventory), "both things dropped, once each (%d)" % dropped.size())
	check(dropped.all(func(n: Node3D) -> bool: return n.global_position.distance_to(fell_at) < 3.0), "where the player fell")
	await wait(2.0)
	check(dropped.all(func(n: Node3D) -> bool: return n.global_position.y > -1.0), "and float there")
	await wait(3.0)
	check(p.state == Player.DOWN, "still down after 5 s")
	p.wake() # what the timer does at 30 s
	check(p.state == Player.WALK and is_equal_approx(p.health, 100.0) and _inventory_empty(p.inventory) and p.is_in_group(&"tk_rider"),
		"up again: whole, empty-handed, riding again")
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
	fell_at = p.global_position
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

	print("seated")
	var base := box(Vector3(5, 2.3, 5), 300.0, Vector3(3, 0.3, 3))
	var stick: RigidBody3D = DeviceTable.scene(&"steering_stick").instantiate()
	c.parts.add_child(stick)
	stick.global_position = Vector3(5, 2.95, 4)
	await step(2)
	c.bonds.bond(stick, base)
	var s := DeviceTable.device(stick) as SteeringStick
	s.read_input = true
	p = player(c, Vector3(5, 2.6, 5.5))
	await wait(1.0)
	check(s.piloted, "standing on its build, the player pilots the stick")
	p.hurt(100.0)
	await step(3)
	check(not s.piloted, "down, the stick has no pilot")
	p.queue_free()
