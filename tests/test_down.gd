# tests/run.sh down
# Going down: what is carried drops where you fell, once; what is held is let go; a stick loses its pilot; three
# seconds later you wake by the Core, whole, with empty hands.
extends TestLib

var c: CityWorld
var core: TowerCore


func items() -> Array:
	return c.parts.get_children().filter(func(n: Node) -> bool: return n.has_meta(&"device"))


func _inventory_empty(inv: Inventory) -> bool:
	return inv.hand_slots.all(func(s: Variant) -> bool: return s == null) \
		and inv.pack_slots.all(func(s: Variant) -> bool: return s == null) \
		and inv.pouch_total() == 0


func _run() -> void:
	c = await city()
	core = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	c.parts.add_child(core)
	core.global_position = Vector3(0, 2.7, 0)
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
	check(p.global_position.distance_to(core.global_position) < 4.0, "beside the Core (%.1f m)" % p.global_position.distance_to(core.global_position))
	check(is_equal_approx(p.health, 100.0) and _inventory_empty(p.inventory) and p.is_in_group(&"tk_rider"), "whole, empty-handed, riding again")
	c.flood.level = 0.0
	p.queue_free()

	print("holding the Core")
	p = player(c, Vector3(-3, 2.1, 0))
	await wait(0.5)
	p.look_at_point(core.global_position)
	await step(2)
	check(p.hand.grab(), "the Core in hand")
	p.hurt(100.0)
	await step(2)
	check(not p.hand.is_holding(), "going down lets it go")
	await wait(0.5)
	check(Vector2(core.linear_velocity.x, core.linear_velocity.z).length() < 0.5, "set down, not thrown")
	await wait(3.5)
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

	print("walled in")
	for d in [Vector3(1.6, 0, 0), Vector3(-1.6, 0, 0), Vector3(0, 0, 1.6), Vector3(0, 0, -1.6)]:
		c.world.build_box(Transform3D(Basis(), core.global_position + d + Vector3(0, 0.5, 0)), Vector3(0.5, 1.5, 2.0) if d.x != 0.0 else Vector3(2.0, 1.5, 0.5), Mat.CONCRETE, true)
	await settle(c.world)
	p = player(c, Vector3(-6, 2.1, -6))
	await wait(0.5)
	p.hurt(100.0)
	check(await until(4.0, func() -> bool: return p.state == Player.WALK), "up again")
	await wait(0.5)
	check(p.global_position.distance_to(core.global_position) < 4.0 and p.global_position.distance_to(core.global_position) > 1.0, "at the nearest free spot (%.1f m)" % p.global_position.distance_to(core.global_position))
	check(p.is_on_floor() and not p.test_move(p.global_transform, Vector3.UP * 0.1), "standing, not stuck in a wall")
