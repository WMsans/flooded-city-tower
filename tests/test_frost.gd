# tests/run.sh frost
# Frost in the voxels: steel that shrugs off a blow warm breaks frozen; frosted timber is slick; frozen fuel will not go
# up in a fire that blasts thawed fuel; wet concrete cracks to rubble as it freezes and dry does not; frozen rubble
# thaws back.
extends TestLib

var w: Dictionary


func block(at: Vector3, material: int, half := Vector3(1, 1, 1)) -> void:
	w.world.build_box(Transform3D(Basis(), at), half, material, true)


func cold(at: Vector3, r := 1.6) -> void:
	w.world.add_element_sphere(at, r, {"temperature": -60.0}, 6.0, 8.0)


func chem(at: Vector3) -> Dictionary:
	return w.world.get_chemistry(at)


func _run() -> void:
	w = await small_world()
	var world: VoxelWorld = w.world
	check(chem(Vector3(8, 8, 8)).has("frost"), "the chemistry of a point says how frosted it is")

	print("steel")
	block(Vector3(8, 4, 8), Mat.STEEL)
	block(Vector3(14, 4, 8), Mat.STEEL)
	await settle(world)
	var blow := (Mat.set_().materials[Mat.STEEL] as VoxelMaterialDef).frozen_shatter_impulse * 1.2
	check(blow > 0.0, "steel has a frozen breaking point (%.0f N s)" % blow)
	check(not world.impact(Vector3(14, 5, 8), blow).changed, "warm steel shrugs off the blow")
	cold(Vector3(8, 5, 8))
	check(await until(6.0, func() -> bool: return chem(Vector3(8, 4.8, 8)).frost > 0.5), "the cold frosts it (%.2f)" % chem(Vector3(8, 4.8, 8)).frost)
	check(world.impact(Vector3(8, 5, 8), blow).changed, "frozen, the same blow shatters it")

	print("timber")
	block(Vector3(20, 4, 8), Mat.TIMBER)
	await settle(world)
	var face := world.raycast(Vector3(20, 9, 8), Vector3.DOWN, 6.0)
	cold(face.position)
	check(await until(6.0, func() -> bool: return chem(face.position - face.normal * 0.25).frost > 0.5), "timber frosts")
	var c: CityWorld = null
	check(Surface.is_slick({"material": Mat.TIMBER, "wetness": 0.0, "frost": chem(face.position - face.normal * 0.25).frost}), "and is slick")

	print("fuel")
	block(Vector3(8, 4, 20), Mat.FUEL, Vector3(0.5, 0.5, 0.5))
	block(Vector3(40, 4, 20), Mat.FUEL, Vector3(0.5, 0.5, 0.5)) # > 8.25 m heat rim from frozen fuel (r=5.5 * 1.5)
	await settle(world)
	cold(Vector3(8, 4, 20), 1.0)
	await until(4.0, func() -> bool: return chem(Vector3(8, 4, 20)).frost > 0.9)
	var booms := []
	world.exploded.connect(func(at: Vector3, _r: float, _x: Dictionary) -> void: booms.append(at))
	for at in [Vector3(8, 4, 20), Vector3(40, 4, 20)]:
		world.add_element_sphere(at, 1.2, {"temperature": 600.0, "fire_strength": 1.0}, 1.0)
	await wait(3.0)
	check(booms.any(func(at: Vector3) -> bool: return at.distance_to(Vector3(40, 4, 20)) < 2.0), "thawed fuel goes up")
	check(not booms.any(func(at: Vector3) -> bool: return at.distance_to(Vector3(8, 4, 20)) < 2.0), "frozen fuel does not")

	print("touching pieces")
	block(Vector3(20, 4, 28), Mat.STEEL, Vector3(1.5, 0.5, 0.5))
	await settle(world)
	var a: RigidBody3D = w.bodies.tear_box(Transform3D(Basis(), Vector3(19.5, 4, 28)), Vector3(0.5, 0.5, 0.5), 250)
	var b: RigidBody3D = w.bodies.tear_box(Transform3D(Basis(), Vector3(20.5, 4, 28)), Vector3(0.5, 0.5, 0.5), 250)
	for p in [a, b]:
		p.freeze = true
	var fa: VoxelFragment = w.bodies.fragment_of(a)
	var fb: VoxelFragment = w.bodies.fragment_of(b)
	check(world.fragments_touch(fa, fb), "two steel pieces side by side")
	world.add_element_sphere(a.global_position, 0.7, {"frost": 1.0}, 4.0, 8.0) # all of a, its face against b too
	check(await until(8.0, func() -> bool: return fb.get_chemistry(b.global_position + Vector3(-0.25, 0, 0)).get("frost", 0.0) > 0.2),
		"frost crosses from one to the other where they touch (%.2f)" % fb.get_chemistry(b.global_position + Vector3(-0.25, 0, 0)).get("frost", 0.0))

	print("concrete and rubble")
	block(Vector3(24, 4, 20), Mat.CONCRETE)
	block(Vector3(28, 4, 20), Mat.CONCRETE)
	await settle(world)
	world.add_element_sphere(Vector3(24, 5, 20), 1.6, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	cold(Vector3(24, 5, 20))
	cold(Vector3(28, 5, 20))
	await wait(8.0)
	var wet_now := inside_material(world, Vector3(24, 4.4, 20))
	check(wet_now == Mat.RUBBLE or wet_now == Mat.PERMAFROST, "wet concrete cracks as it freezes (%d)" % wet_now)
	var dry_now := inside_material(world, Vector3(28, 4.4, 20))
	check(dry_now == Mat.CONCRETE or dry_now == Mat.BROKEN_CONCRETE, "dry concrete does not (%d; tearing the sample shows its broken inside)" % dry_now)
	block(Vector3(8, 4, 28), Mat.PERMAFROST)
	await settle(world)
	world.add_element_sphere(Vector3(8, 5, 28), 1.6, {"temperature": 30.0}, 6.0, 8.0)
	await wait(8.0)
	var thawed := inside_material(world, Vector3(8, 4.4, 28))
	check(thawed == Mat.RUBBLE, "frozen rubble thaws back to rubble (%d)" % thawed)
