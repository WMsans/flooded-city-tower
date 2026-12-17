# tests/run.sh raft_growth
# VoxelFragment.build_sphere: growing a torn body updates volume, mass, COM, boxes, origin shift, chemistry, and MAX_FRAGMENT_CELLS cap.
extends TestLib


func _run() -> void:
	var w := await small_world()
	var world: VoxelWorld = w.world
	var bodies: Bodies = w.bodies

	print("tear 1m foam cube")
	var at := Vector3(16, 16, 16)
	world.build_box(Transform3D(Basis(), at), Vector3(0.5, 0.5, 0.5), Mat.FOAM, true)
	await settle(world)
	var body: RigidBody3D = bodies.tear_box(Transform3D(Basis(), at), Vector3(0.6, 0.6, 0.6), 250)
	check(body != null, "tear_box produces a foam body")
	if body == null:
		return
	body.freeze = true
	var frag: VoxelFragment = bodies.fragment_of(body)
	check(frag != null, "body has a VoxelFragment")
	if frag == null:
		return

	var vol0 := frag.get_volume()
	var mass0 := body.mass
	var com0 := body.center_of_mass
	var mesh_inst := body.get_node("VoxelMesh") as MeshInstance3D
	var old_face_x := mesh_inst.get_aabb().end.x
	var old_point := body.global_position

	print("build_sphere off +x face")
	var res: Dictionary = frag.build_sphere(body.to_global(Vector3(old_face_x + 1.2, 0.0, 0.0)), 0.6, Mat.FOAM)
	check(res.get("changed", false) == true, "build_sphere changed = true")
	var added: float = float(res.get("volume", 0.0))
	check(added > 0.3, "build_sphere added volume %.3f > 0.3" % added)
	await settle(world)

	check(absf(frag.get_volume() - (vol0 + added)) < 0.005,
		"fragment volume grew by %.3f (%.3f -> %.3f)" % [added, vol0, frag.get_volume()])
	check(body.mass > mass0, "body mass grew (%.3f -> %.3f)" % [mass0, body.mass])
	check(body.center_of_mass.x > com0.x + 0.1,
		"body COM moved toward +x (%.3f -> %.3f)" % [com0.x, body.center_of_mass.x])
	var boxes := frag.get_collision_boxes()
	var max_box_x := -1e9
	for b: AABB in boxes:
		max_box_x = maxf(max_box_x, b.end.x)
	check(not boxes.is_empty() and max_box_x > old_face_x + 0.5,
		"collision boxes reach past old +x face (%.3f > %.3f)" % [max_box_x, old_face_x])
	check(frag.get_material(old_point) == Mat.FOAM,
		"old voxels still read Mat.FOAM (%d)" % frag.get_material(old_point))

	print("multi-chunk +x, -x growth with chemistry, and MAX_FRAGMENT_CELLS cap")
	var elem := world.add_element_sphere(old_point, 0.8, {"wetness": 1.0, "temperature": 110.0}, 5.0, 20.0)
	check(await until(4.0, func() -> bool: return float(frag.get_chemistry(old_point).get("wetness", 0.0)) > 0.7),
		"old cube wetted before -x grow (wet=%.2f)" % float(frag.get_chemistry(old_point).get("wetness", 0.0)))
	world.remove_element(elem)

	# Grow past -x bound (forces lo[0] > 0 and origin shift)
	var neg_res: Dictionary = frag.build_sphere(body.to_global(Vector3(-3.0, 0.0, 0.0)), 0.6, Mat.FOAM)
	check(neg_res.get("changed", false) == true, "build_sphere past -x bound succeeds")
	await settle(world)
	await wait(0.35) # allow multiple chemistry ticks after grow to verify SimSet preserved the cells
	check(frag.get_material(old_point) == Mat.FOAM, "old voxels survive -x origin shift")
	var chem_after := frag.get_chemistry(old_point)
	check(float(chem_after.get("wetness", 0.0)) > 0.5 and float(chem_after.get("temperature", 0.0)) > 60.0,
		"chemistry cell at old_point preserved across -x grow (wet=%.2f, temp=%.1f)" % [
			float(chem_after.get("wetness", 0.0)), float(chem_after.get("temperature", 0.0))])

	# Grow far along +x (long raft past 1 chunk, within MAX_FRAGMENT_CELLS)
	var far_res: Dictionary = frag.build_sphere(body.to_global(Vector3(10.0, 0.0, 0.0)), 0.6, Mat.FOAM)
	check(far_res.get("changed", false) == true, "build_sphere past +x chunk bound succeeds")
	await settle(world)
	var max_box_far := -1e9
	for b: AABB in frag.get_collision_boxes():
		max_box_far = maxf(max_box_far, b.end.x)
	check(max_box_far > 9.5, "collision boxes reach +x grown sphere (%.2f)" % max_box_far)

	# Refuse build past MAX_FRAGMENT_CELLS
	var vol_before_refuse := frag.get_volume()
	var refuse_res: Dictionary = frag.build_sphere(body.to_global(Vector3(0.0, 30.0, 0.0)), 20.0, Mat.FOAM)
	check(refuse_res.get("changed", true) == false and float(refuse_res.get("volume", 1.0)) == 0.0,
		"build_sphere past MAX_FRAGMENT_CELLS is refused")
	check(is_equal_approx(frag.get_volume(), vol_before_refuse), "refused build leaves volume unchanged")

	print("fractional-origin rotated -x boundary build preserves chemistry")
	var at2 := Vector3(28.0, 16.0, 16.0)
	world.build_box(Transform3D(Basis(), at2), Vector3(0.5, 0.5, 0.5), Mat.FOAM, true)
	world.build_box(Transform3D(Basis(), at2 + Vector3(0.25, 0.0, 0.0)), Vector3(0.4, 0.4, 0.4), Mat.FOAM, true)
	await settle(world)
	var rot_xf := Transform3D(Basis(Vector3.UP, 0.35), at2 + Vector3(0.1, 0.0, 0.0))
	var body2: RigidBody3D = bodies.tear_box(rot_xf, Vector3(0.9, 0.9, 0.9), 250)
	check(body2 != null, "rotated asymmetric tear_box produces a foam body")
	if body2 == null:
		return
	body2.freeze = true
	var frag2: VoxelFragment = bodies.fragment_of(body2)
	check(frag2 != null, "body2 has a VoxelFragment")
	if frag2 == null:
		return
	var p2 := body2.global_position
	var mesh2 := body2.get_node("VoxelMesh") as MeshInstance3D
	var edge2 := body2.to_global(Vector3(mesh2.get_aabb().end.x - 0.15, 0.0, 0.0))
	var elem2 := world.add_element_sphere(p2, 1.0, {"wetness": 1.0, "temperature": 110.0}, 5.0, 20.0)
	check(await until(4.0, func() -> bool:
		return float(frag2.get_chemistry(p2).get("wetness", 0.0)) > 0.7 and float(frag2.get_chemistry(edge2).get("wetness", 0.0)) > 0.5
	), "fractional-origin body wetted before -x boundary build")
	world.remove_element(elem2)
	var bnd_res: Dictionary = frag2.build_sphere(body2.to_global(Vector3(-2.77, 0.0, 0.0)), 0.6, Mat.FOAM)
	check(bnd_res.get("changed", false) == true, "fractional-origin -x boundary build_sphere succeeds")
	await settle(world)
	await wait(0.35)
	check(frag2.get_material(p2) == Mat.FOAM, "fractional-origin voxels survive -x boundary build")
	var chem2 := frag2.get_chemistry(p2)
	var chem_edge2 := frag2.get_chemistry(edge2)
	check(float(chem2.get("wetness", 0.0)) > 0.5 and float(chem2.get("temperature", 0.0)) > 60.0,
		"center chemistry preserved on fractional-origin -x grow (wet=%.2f, temp=%.1f)" % [
			float(chem2.get("wetness", 0.0)), float(chem2.get("temperature", 0.0))])
	check(float(chem_edge2.get("wetness", 0.0)) > 0.35 and float(chem_edge2.get("temperature", 0.0)) > 50.0,
		"+x edge chemistry preserved without 1-cell shift on fractional-origin -x grow (wet=%.2f, temp=%.1f)" % [
			float(chem_edge2.get("wetness", 0.0)), float(chem_edge2.get("temperature", 0.0))])
