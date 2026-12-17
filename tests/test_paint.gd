# tests/run.sh paint
# VoxelWorld.paint_sphere and VoxelFragment.paint_sphere: material veneer without changing shape, density, or foundation.
extends TestLib


func _run() -> void:
	var c := await city()
	var world := c.world
	var bodies := c.bodies

	print("VoxelWorld.paint_sphere on concrete wall")
	# Thick concrete wall on the foundation: x in [-5.75, -2.25], y in [2, 6], z in [-3, 3].
	world.build_box(Transform3D(Basis(), Vector3(-4.0, 4.0, 0.0)), Vector3(1.75, 2.0, 3.0), Mat.CONCRETE, true)
	await settle(world)

	var hit := world.raycast(Vector3(0.0, 4.25, -0.75), Vector3(-1.0, 0.0, 0.0), 6.0)
	check(not hit.is_empty() and hit.material == Mat.CONCRETE, "concrete wall hit before paint (%s)" % [hit])
	var surf: Vector3 = hit.position
	var nrm: Vector3 = hit.normal
	var dens_surf0 := world.get_density(surf)
	var dens_in0 := world.get_density(surf - nrm * 0.25)

	var res: Dictionary = world.paint_sphere(surf, 1.5, Mat.GLASS)
	check(res.get("changed", false) == true, "paint_sphere changed = true")
	check(float(res.get("volume", 0.0)) > 0.0, "paint_sphere painted volume %.3f > 0" % float(res.get("volume", 0.0)))
	await settle(world)

	check(is_equal_approx(world.get_density(surf), dens_surf0),
		"get_density unchanged at surface (%.3f vs %.3f)" % [world.get_density(surf), dens_surf0])
	check(is_equal_approx(world.get_density(surf - nrm * 0.25), dens_in0),
		"get_density unchanged just inside (%.3f vs %.3f)" % [world.get_density(surf - nrm * 0.25), dens_in0])

	var hit_after := world.raycast(Vector3(0.0, 4.25, -0.75), Vector3(-1.0, 0.0, 0.0), 6.0)
	check(not hit_after.is_empty() and hit_after.material == Mat.GLASS,
		"raycast after paint reads Mat.GLASS (%s)" % [hit_after])

	var surf_mat := inside_material(world, surf - nrm * 0.2)
	check(surf_mat == Mat.GLASS, "inside_material at surface - normal*0.2 is Mat.GLASS (%d)" % surf_mat)

	var deep_default := inside_material(world, surf + Vector3(0.0, 0.0, 1.5) - nrm * 1.0)
	check(deep_default == Mat.CONCRETE or deep_default == Mat.BROKEN_CONCRETE,
		"inside_material 1 m deep is still concrete (%d)" % deep_default)

	# Second thick wall with off-grid front face (x = 4.0 - 1.65 = 2.35) and depth = 0.3, plus exact Mat.CONCRETE deep check.
	world.build_box(Transform3D(Basis(), Vector3(4.0, 4.0, 0.0)), Vector3(1.65, 2.0, 2.0), Mat.CONCRETE, true)
	await settle(world)
	var hit2 := world.raycast(Vector3(0.0, 4.25, 0.25), Vector3(1.0, 0.0, 0.0), 6.0)
	check(not hit2.is_empty() and hit2.material == Mat.CONCRETE, "off-grid concrete wall hit (%s)" % [hit2])
	var surf2: Vector3 = hit2.position
	var nrm2: Vector3 = hit2.normal
	var res2: Dictionary = world.paint_sphere(surf2, 1.5, Mat.GLASS, 0.3)
	check(res2.get("changed", false) == true, "off-grid depth=0.3 paint_sphere changed = true")
	await settle(world)
	var hit2_after := world.raycast(Vector3(0.0, 4.25, 0.25), Vector3(1.0, 0.0, 0.0), 6.0)
	check(not hit2_after.is_empty() and hit2_after.material == Mat.GLASS,
		"off-grid raycast after paint reads Mat.GLASS (%s)" % [hit2_after])
	var dup_res: Dictionary = world.paint_sphere(surf2, 1.5, Mat.GLASS, 0.3)
	check(dup_res.get("changed", true) == false and float(dup_res.get("volume", 1.0)) == 0.0,
		"re-painting same material changes nothing")
	var surf2_mat := inside_material(world, surf2 + Vector3(0.0, 0.0, -0.75) - nrm2 * 0.2)
	check(surf2_mat == Mat.GLASS, "off-grid inside_material at surface - normal*0.2 is Mat.GLASS (%d)" % surf2_mat)
	world.expose_inner_material = false
	var deep2 := inside_material(world, surf2 + Vector3(0.0, 0.0, 0.75) - nrm2 * 1.0)
	world.expose_inner_material = true
	check(deep2 == Mat.CONCRETE, "inside_material 1 m deep (raw) is Mat.CONCRETE (%d)" % deep2)

	print("foundation skipped")
	var found_pos := Vector3(4.0, 2.0, 5.0)
	var found_res: Dictionary = world.paint_sphere(found_pos, 1.5, Mat.GLASS)
	check(found_res.get("changed", true) == false and float(found_res.get("volume", 1.0)) == 0.0,
		"painting the foundation changes nothing (%s)" % [found_res])
	var found_hit := world.raycast(Vector3(4.0, 4.0, 5.0), Vector3.DOWN, 4.0)
	check(not found_hit.is_empty() and found_hit.material == Mat.FOUNDATION,
		"foundation material unchanged (%s)" % [found_hit])

	print("VoxelFragment.paint_sphere")
	world.expose_inner_material = false
	var blk_pos := Vector3(0.0, 4.5, -5.0)
	world.build_box(Transform3D(Basis(), blk_pos), Vector3(1.25, 1.0, 1.0), Mat.CONCRETE, true)
	await settle(world)
	var body: RigidBody3D = bodies.tear_box(Transform3D(Basis(), blk_pos), Vector3(1.4, 1.1, 1.1), 250)
	world.expose_inner_material = true
	check(body != null, "tear_box creates concrete fragment body")
	if body == null:
		return
	body.freeze = true
	var frag := bodies.fragment_of(body)
	check(frag != null, "body has VoxelFragment")
	if frag == null:
		return

	var changed_hits := [0]
	world.fragment_changed.connect(func(f: VoxelFragment, _r: Dictionary) -> void:
		if f == frag:
			changed_hits[0] += 1)

	var vol0 := frag.get_volume()
	var mass0 := body.mass
	var f_surf := body.to_global(Vector3(1.25, 0.0, 0.0))
	var f_norm := body.global_basis * Vector3(1.0, 0.0, 0.0)
	var fdens0 := frag.get_density(f_surf)

	var fres: Dictionary = frag.paint_sphere(f_surf, 1.5, Mat.GLASS)
	check(fres.get("changed", false) == true and float(fres.get("volume", 0.0)) > 0.0,
		"fragment paint_sphere changed=%s volume=%.3f" % [fres.get("changed"), float(fres.get("volume", 0.0))])
	check(is_equal_approx(frag.get_volume(), vol0),
		"fragment volume unchanged (%.3f vs %.3f)" % [frag.get_volume(), vol0])
	check(is_equal_approx(frag.get_density(f_surf), fdens0),
		"fragment density unchanged at surface (%.3f vs %.3f)" % [frag.get_density(f_surf), fdens0])
	check(frag.get_material(f_surf - f_norm * 0.2) == Mat.GLASS,
		"fragment surface get_material is Mat.GLASS (%d)" % frag.get_material(f_surf - f_norm * 0.2))
	check(frag.get_material(f_surf - f_norm * 1.2) == Mat.CONCRETE,
		"fragment deep get_material is still Mat.CONCRETE (%d)" % frag.get_material(f_surf - f_norm * 1.2))

	await settle(world)
	check(changed_hits[0] > 0, "fragment_changed signal emitted on paint")
	check(body.mass < mass0, "body mass updated from refresh_state (%.1f -> %.1f)" % [mass0, body.mass])
	var mesh := frag.get_mesh()
	var glass_verts := 0
	if mesh and mesh.get_surface_count() > 0:
		var arrays := mesh.surface_get_arrays(0)
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for col: Color in cols:
			if roundi(col.r * 255.0) == Mat.GLASS:
				glass_verts += 1
	check(glass_verts > 0, "fragment mesh vertex colors updated to Mat.GLASS (%d verts)" % glass_verts)
	body.queue_free()
