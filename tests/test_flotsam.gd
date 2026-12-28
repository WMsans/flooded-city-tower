# tests/run.sh flotsam
# Floating salvage: bigger multi-shard buoyant chunks around players on open water, replenished within the debris budget.
extends TestLib


func _extent(b: RigidBody3D) -> float:
	var box := AABB()
	var first := true
	for ch in b.get_children():
		var m := ch as MeshInstance3D
		if m == null or m.mesh == null:
			continue
		var a: AABB = m.transform * m.mesh.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return maxf(box.size.x, maxf(box.size.y, box.size.z))


func _run() -> void:
	var c := await city()
	print("large floating chunk")
	var piece := c.debris.spawn_floating(Vector3(30.0, 0.4, 0.0), Mat.FOAM)
	check(piece != null, "spawn_floating makes a body")
	if piece == null:
		return
	check(piece.get_meta(&"terrain_piece", false) and piece.get_meta(&"floating_chunk", false), "chunk is a terrain piece and marked floating")
	check(piece.get_meta(&"material_id", -1) == Mat.FOAM, "chunk carries its material")
	check(int(piece.get_meta(&"piece_value", 0)) >= 2, "chunk is worth multiple units (%s)" % piece.get_meta(&"piece_value"))
	check(piece.get_shape_owners().size() >= 2, "chunk has multiple collision parts (%d)" % piece.get_shape_owners().size())
	check(_extent(piece) >= 1.1, "chunk is visibly bigger than a single shard (%.2f m)" % _extent(piece))
	check(piece.mass > 4.0, "chunk mass follows its volume and density (%.1f kg)" % piece.mass)
	await wait(2.0)
	check(absf(piece.global_position.y - c.flood.level) < 1.0,
		"large foam chunk floats at the waterline (y=%.2f)" % piece.global_position.y)
	piece.queue_free()
	await step(1)

	print("field of drifting salvage")
	var p := player(c, Vector3(30.0, 1.0, 0.0))
	check(await until(5.0, func() -> bool: return c.debris.piece_count() >= 10),
		"flotsam field fills around an active player (%d pieces)" % c.debris.piece_count())
	await wait(1.0)
	var chunks: Array[RigidBody3D] = []
	for n in c.debris.get_children():
		var rb := n as RigidBody3D
		if rb != null and rb.has_meta(&"floating_chunk"):
			chunks.append(rb)
	check(chunks.size() >= 10, "field holds more than a handful of chunks (%d)" % chunks.size())
	check(chunks.size() <= Flotsam.MAX_TOTAL, "field stays under its cap (%d <= %d)" % [chunks.size(), Flotsam.MAX_TOTAL])
	check(chunks.all(func(b: RigidBody3D) -> bool: return b.get_meta(&"material_id") in Flotsam.MATS),
		"every field chunk is buoyant foam or timber")
	check(chunks.all(func(b: RigidBody3D) -> bool: return b.get_shape_owners().size() >= 2),
		"every field chunk is a multi-part chunk")
	check(chunks.all(func(b: RigidBody3D) -> bool:
		return Vector2(b.global_position.x - p.global_position.x, b.global_position.z - p.global_position.z).length() <= Flotsam.RANGE + 1.0),
		"every field chunk lies within reach of the player")
	await wait(2.0)
	check(chunks.all(func(b: RigidBody3D) -> bool:
		return not is_instance_valid(b) or absf(b.global_position.y - c.flood.level) < 1.0),
		"field chunks float at the waterline")
	p.queue_free()
