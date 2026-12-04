# tests/run.sh debris
extends TestLib

func _run() -> void:
	var c := await city()
	check(c.debris != null, "CityWorld has debris manager")
	if c.debris == null:
		return
	var piece := c.debris.spawn_piece(Vector3(0, 4, 0), Mat.CONCRETE, Vector3.UP)
	check(piece != null and piece.collision_layer == 8 and piece.collision_mask == 9, "piece on layer 8, mask 1|8")
	check(piece.get_meta(&"terrain_piece", false) and piece.get_meta(&"material_id", -1) == Mat.CONCRETE and piece.get_meta(&"piece_value", 0) == 1, "piece carries material meta")
	check(is_equal_approx(piece.mass, 4.0), "piece has mass 4.0")

	var has_timer := false
	for ch in piece.get_children():
		if ch is Timer and is_equal_approx((ch as Timer).wait_time, TerrainDebris.DESPAWN_SECONDS):
			has_timer = true
	check(has_timer, "piece has 45s despawn timer")

	var m0 := c.debris.shard_mesh(0)
	var m3 := c.debris.shard_mesh(3)
	var mat_conc := c.debris.shard_material(Mat.CONCRETE) as StandardMaterial3D
	var mat_broken := c.debris.shard_material(Mat.BROKEN_CONCRETE) as StandardMaterial3D
	check(m0 != null and m3 != null and m0 != m3 and c.debris.shard_mesh(4) == m0, "exposes 4 shard meshes")
	check(mat_conc != null and mat_broken != null and mat_conc.albedo_texture == mat_broken.albedo_texture, "shard_material follows inner_material")
	check(c.debris.shard_material(Mat.CONCRETE) == mat_conc, "shard_material caches material per id")

	var empty_burst := c.debris.burst({}, Vector3(0, 4, 0), 3.0, 1.2)
	check(empty_burst.is_empty(), "empty burst spawns nothing")

	var spawned := c.debris.burst({"removed": {Mat.TIMBER: 2.0, Mat.CONCRETE: 0.5}}, Vector3(0, 4, 0), 3.0, 1.2)
	check(spawned.size() >= 2 and spawned.size() <= 16, "burst converts removed volume to pieces (%d)" % spawned.size())

	for i in TerrainDebris.MAX_PIECES + 15:
		c.debris.spawn_piece(Vector3(0, 5, 0), Mat.ROCK)
	await step(2)
	check(c.debris.piece_count() <= TerrainDebris.MAX_PIECES, "enforces MAX_PIECES cap (%d)" % c.debris.piece_count())
