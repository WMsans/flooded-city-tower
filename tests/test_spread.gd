# tests/run.sh spread
# Two general rules of the voxels: water seeps from a wet thing into what it touches, and something hot that does not
# burn (steel out of a fire) lights what it touches if that burns.
extends TestLib


func _run() -> void:
	var c := await city()
	var at := Vector3(0, 4.5, -4) # above the flood plane, under which nothing lights
	c.world.build_box(Transform3D(Basis(), at + Vector3(-1, 0, 0)), Vector3(1, 0.5, 0.5), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(1, 0, 0)), Vector3(1, 0.5, 0.5), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(-1, 0, 4)), Vector3(1, 0.5, 0.5), Mat.STEEL, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(1, 0, 4)), Vector3(1, 0.5, 0.5), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(-1, 0, 8)), Vector3(1, 0.5, 0.5), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), at + Vector3(1, 0, 8)), Vector3(1, 0.5, 0.5), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(at + Vector3(-1.4, 0, 0), 0.7, {"wetness": 1.0}, 3.0, 8.0)
	check(await until(4.0, func() -> bool: return c.world.get_chemistry(at + Vector3(0.3, 0, 0)).wetness > 0.2),
		"soaked timber wets the concrete it touches (%.2f)" % c.world.get_chemistry(at + Vector3(0.3, 0, 0)).wetness)
	c.world.add_element_sphere(at + Vector3(-1, 0, 4), 1.2, {"temperature": 900.0}, 4.0, 8.0) # heat, no flame: red-hot
	var timber_box := AABB(at + Vector3(0, -0.6, 3.4), Vector3(2.2, 1.2, 1.2))
	check(await until(7.0, func() -> bool: return not c.world.get_burning_points(timber_box, 1).is_empty()),
		"red-hot steel sets the timber it touches alight (timber at %.0f°)" % c.world.get_chemistry(at + Vector3(0.1, 0, 4)).temperature)
	c.world.add_element_sphere(at + Vector3(-1, 0, 8), 0.9, {"temperature": 300.0}, 2.0, 8.0)
	await wait(3.0)
	check(c.world.get_burning_points(AABB(at + Vector3(0, -0.6, 7.4), Vector3(2.2, 1.2, 1.2)), 1).is_empty(), "warm concrete does not")
