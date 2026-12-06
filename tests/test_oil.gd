# tests/run.sh oil
# Oil chemistry in the game: drum splatter on blast, oil-capable bucket, oiled surfaces/bodies, grip loss, and wind vapour.
extends TestLib

const BUCKET := preload("res://game/items/bucket.tscn")


func _run() -> void:
	var c := await city()
	var viewer := VoxelViewer.new()
	viewer.view_distance = 48.0
	viewer.chemistry_distance = 32.0
	viewer.position = Vector3(0, 12, 0)
	_root.add_child(viewer)

	# Build a clean concrete platform above the foundation so tests don't collide with city geometry.
	var pad := Vector3(0, 10, 0)
	c.world.build_box(Transform3D(Basis(), pad), Vector3(12, 0.5, 6), Mat.CONCRETE, true)
	await settle(c.world)

	print("drum splatter")
	var drum_at := pad + Vector3(-8, 1.0, 0)
	c.world.build_cylinder(Transform3D(Basis(), drum_at), 0.45, 0.6, Mat.FUEL, true)
	await settle(c.world)
	c.world.add_element_sphere(drum_at, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	await wait(2.0)
	var near_drum := pad + Vector3(-3.5, 0.25, 0) # on the crater rim, outside the 4 m blast hole
	var oil_near_drum: float = c.world.get_chemistry(near_drum).get("oil", 0.0)
	check(oil_near_drum > 0.3, "fuel drum blast splatters oil onto crater rim concrete (%.2f)" % oil_near_drum)

	print("non-fuel blast does not splatter oil")
	var bomb_pad := pad + Vector3(8, 0.25, 0)
	var bomb: RigidBody3D = DeviceTable.scene(&"time_bomb").instantiate()
	c.parts.add_child(bomb)
	bomb.global_position = bomb_pad + Vector3(0, 0.7, 0)
	bomb.freeze = true
	DeviceTable.device(bomb).active = true
	await wait(3.5)
	var oil_near_bomb: float = c.world.get_chemistry(bomb_pad + Vector3(1.5, 0.0, 0)).get("oil", 0.0)
	check(oil_near_bomb < 0.05, "non-fuel explosion does not splatter oil (%.2f)" % oil_near_bomb)

	print("oil bucket")
	var fuel_src := pad + Vector3(-2, 1.0, 3)
	c.world.build_cylinder(Transform3D(Basis(), fuel_src), 0.45, 0.6, Mat.FUEL, true)
	await settle(c.world)
	var bucket := BUCKET.instantiate() as Bucket
	c.parts.add_child(bucket)
	bucket.freeze = true
	bucket.global_position = fuel_src + Vector3(0, 1.0, 0)
	check(bucket.fill(c, fuel_src), "bucket fills from a fuel drum")
	check(bucket.full and bucket.contents == &"oil", "bucket contents is oil (%s)" % [bucket.contents])
	var splash_at := pad + Vector3(2, 0.25, 3)
	bucket.splash(c, splash_at)
	check(not bucket.full and bucket.contents == &"", "bucket empties after splash")
	await wait(0.6)
	var splashed_oil: float = c.world.get_chemistry(splash_at).get("oil", 0.0)
	check(splashed_oil > 0.3, "oil splash coats concrete (%.2f)" % splashed_oil)
	c.world.add_element_sphere(splash_at, 0.7, {"temperature": 600.0, "fire_strength": 1.0}, 0.6, 10.0)
	await wait(0.8)
	check(c.world.get_chemistry(splash_at).get("burning", false), "oiled concrete ignites and burns")
	check(c.world.get_density(splash_at) > 0.5, "concrete voxel stays intact while oil burns on it")

	# Bucket still fills water from the flood.
	check(bucket.fill(c, Vector3(0, -1.0, 0)), "bucket still fills from flood")
	check(bucket.full and bucket.contents == &"water", "flood fill sets contents to water (%s)" % [bucket.contents])
