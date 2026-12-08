# tests/run.sh down
# Going down: what is carried drops where you fell, once; what is held is let go; a stick loses its pilot; three
# seconds later you wake, whole, with empty hands.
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
	check(await until(2.0, func() -> bool: return p.state != Player.DOWN), "3 s later, up again")
	check(is_equal_approx(p.health, 100.0) and _inventory_empty(p.inventory) and p.is_in_group(&"tk_rider"), "whole, empty-handed, riding again")
	c.flood.level = 0.0
	p.queue_free()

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
	await wait(3.5)
	p.queue_free()
