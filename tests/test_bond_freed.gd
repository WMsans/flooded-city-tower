# tests/run.sh bond_freed
# Parts glued together and still, then freed: their island must go with them, leaving nothing to hit and no freed
# part for a hit to name (tk_build's BondServer kept such islands while they did not move).
extends TestLib


func _run() -> void:
	var w := await small_world()
	var a := box(Vector3(0, 3, 0), 10.0, Vector3(1, 0.5, 1))
	var b := box(Vector3(0, 3.5, 0), 10.0, Vector3(1, 0.5, 1))
	a.freeze = true
	b.freeze = true
	await step(2)
	check(w.bonds.bond(a, b), "two still boxes glue")
	await step(3)
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, 6, 0), Vector3(0, 2.6, 0))
	check(not get_root().get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "the glued pair is there to hit")
	a.queue_free()
	b.queue_free()
	await step(3)
	var hit := get_root().get_world_3d().direct_space_state.intersect_ray(q)
	check(hit.is_empty(), "freed, nothing of them is left to hit (%s)" % hit.get("collider"))
