# tests/run.sh devices
# The fourteen devices: each loads at full weight, can be grabbed and glued, runs, wears out and is consumed.
extends TestLib

const MASS := {&"fan": 300, &"steering_stick": 100, &"balloon": 600, &"flame": 100, &"shock": 100, &"spring": 1000,
	&"time_bomb": 300, &"trigger": 80, &"rocket": 300, &"cannon": 100, &"wheel": 200, &"hover_plate": 2500,
	&"stabilizer": 100, &"chiller": 100}


func _run() -> void:
	var c := await city()
	check(DeviceTable.NAMES.size() == 14 and MASS.keys().all(func(n: StringName) -> bool: return DeviceTable.NAMES.has(n)), "fourteen")
	var x := -6.0
	for n: StringName in DeviceTable.NAMES:
		var part: RigidBody3D = DeviceTable.scene(n).instantiate()
		c.parts.add_child(part)
		part.global_position = Vector3(x, 3.0, -5)
		var d := DeviceTable.device(part)
		check(d != null and is_equal_approx(part.mass, MASS[n]), "%s: %d kg" % [n, MASS[n]])
		check(not part.has_meta(&"tk_no_grab") and not part.has_meta(&"tk_no_bond"), "%s can be grabbed and glued" % n)
		var base := box(Vector3(x, 2.3, -3.5), 50.0, Vector3(1, 0.5, 1))
		await wait(0.6)
		part.global_position = base.global_position + Vector3(0, 0.25 + part.get_meta(&"half_height", 0.4), 0)
		await step(2)
		check(c.bonds.bond(part, base), "%s glues" % n)
		check(is_equal_approx(d.hit_toggle, 200.0), "%s switches on a hard blow" % n)
		d.active = true
		await step(3)
		check(d.active, "%s runs" % n)
		if d is TimeBomb:
			(d as TimeBomb).explode()
		else:
			check(d.durability > 0.0 and d.consume_on_burnout, "%s wears out" % n)
			d.spend(d.durability)
		await step(3)
		check(not is_instance_valid(part), "%s is consumed" % n)
		base.queue_free()
		x += 1.0
	var spring: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
	check(is_equal_approx((DeviceTable.device(spring) as Spring).launch, 1200.0) and is_equal_approx(DeviceTable.device(spring).durability, 20.0), "spring: 1200 N s, 20 uses")
	var bomb: RigidBody3D = DeviceTable.scene(&"time_bomb").instantiate()
	check(is_equal_approx((DeviceTable.device(bomb) as TimeBomb).strength, 12000.0), "time bomb: 12000 N s")
	var cannon: RigidBody3D = DeviceTable.scene(&"cannon").instantiate()
	check(is_equal_approx((DeviceTable.device(cannon) as Cannon).recoil, 800.0), "cannon: 800 N s")
	var rocket: RigidBody3D = DeviceTable.scene(&"rocket").instantiate()
	check(is_equal_approx(DeviceTable.device(rocket).durability, 10.0), "rocket: 10 s")
	for n in [spring, bomb, cannon, rocket]:
		n.free()

	print("chiller")
	var target := Vector3(0, 2.6, 5)
	c.world.build_box(Transform3D(Basis(), target), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	await settle(c.world)
	var chiller: RigidBody3D = DeviceTable.scene(&"chiller").instantiate()
	c.parts.add_child(chiller)
	chiller.global_position = target + Vector3(0, 0.5, 2.5)
	chiller.freeze = true
	DeviceTable.device(chiller).active = true
	check(await until(5.0, func() -> bool: return c.world.get_chemistry(target + Vector3(0, 0.3, 0.6)).temperature < -5.0),
		"chills what is in front of it (%.1f)" % c.world.get_chemistry(target + Vector3(0, 0.3, 0.6)).temperature)
	var crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	crate.set_meta(&"contents", &"fan")
	c.parts.add_child(crate)
	crate.global_position = Vector3(4, 2.6, 4)
	await wait(0.3)
	var got: Node3D = crate.open()
	check(got != null and DeviceTable.device(got) is Fan and not is_instance_valid(crate) or crate.is_queued_for_deletion(), "a crate opens to what it holds")

	print("bomb on the foundation")
	var on_base: RigidBody3D = DeviceTable.scene(&"time_bomb").instantiate()
	c.parts.add_child(on_base)
	on_base.global_position = Vector3(0, 2.6, 0)
	await step(30)
	(DeviceTable.device(on_base) as TimeBomb).explode()
	await wait(0.5)
	var leaked := []
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for at in [Vector3(1.13, 0, 0), Vector3(-1.13, 0, 0), Vector3(0, 0, 1.13), Vector3(0, 0, -1.13)]:
		ray.from = at + Vector3.UP * 12.0
		ray.to = at + Vector3.DOWN * 30.0
		var hit := c.world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty() and hit.position.y > 2.1:
			leaked.append(hit.position)
	check(leaked.is_empty(), "the foundation is blast-proof, so no piece is built and left behind (%s)" % [leaked])
