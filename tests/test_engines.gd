# tests/run.sh engines
# Both engine copies load and work together.
extends TestLib

func _run() -> void:
	var w := await small_world()
	w.world.build_box(Transform3D(Basis(), Vector3(8, 4, 8)), Vector3(2, 1, 2), 2, true)
	await wait(1.0)
	var part: RigidBody3D = w.bridge.tear_box(Transform3D(Basis(), Vector3(8, 4, 8)), Vector3(1, 1, 1), 250)
	check(part != null, "a torn voxel box becomes a part")
	check(part.mass > 3000.0 and part.mass < 6000.0, "weighing real timber (%.0f kg)" % part.mass)
	w.bonds.set_anchored(part, true)
	check(w.bonds.is_anchored(part), "and can be anchored")
