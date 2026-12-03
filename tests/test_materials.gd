# tests/run.sh materials
# The city's material set: the ids the generator writes, what floats, what cannot be broken, what timber burns to.
extends TestLib

const FLOATS := {
	"TIMBER": true, "RUBBER": true, "FOAM": true, "OVERGROWTH": true,
	"FOLIAGE": true, "SNOW": true, "GLASS": true,
	"CONCRETE": false, "STEEL": false, "RUBBLE": false,
	"BRICK": false, "ROCK": false, "SAND": false, "RUSTED_STEEL": false,
	"MOSS_STONE": false, "CLIFF_ROCK": false, "WEATHERED_STONE": false,
}


func _run() -> void:
	var defs := Mat.set_().materials
	check(defs.size() == 25, "25 materials (%d)" % defs.size())
	var ids: Dictionary = (load("res://game/materials/material_ids.gd") as Script).get_script_constant_map()
	check(ids.size() == 25, "25 ids")
	for n: String in ids:
		check(defs[ids[n]].name.to_upper().replace(" ", "_") == n, "%d is %s" % [ids[n], n])
	var textured := ["RUBBLE", "CONCRETE", "TIMBER", "BROKEN_CONCRETE", "FOUNDATION", "ICE", "SLUDGE", "PERMAFROST",
		"BRICK", "OVERGROWTH", "ROCK", "SAND", "RUSTED_STEEL",
		"MOSS_STONE", "CLIFF_ROCK", "FOLIAGE", "SNOW", "WEATHERED_STONE"]
	for n: String in textured:
		var d: VoxelMaterialDef = defs[ids[n]]
		check(d.albedo != null and d.normal != null and d.roughness_map != null and d.ao_map != null, "%s has all four maps" % n)
		check(d.albedo.get_size() == Vector2(1024, 1024), "%s albedo is the array size" % n)
	var w := await small_world()
	var idx := 0
	for n: String in FLOATS:
		var at := Vector3(8.0 + (idx % 4) * 6.0, 6.0, 8.0 + int(idx / 4) * 6.0)
		idx += 1
		w.world.build_box(Transform3D(Basis(), at), Vector3(1.5, 1.5, 1.5), ids[n], true)
		await settle(w.world)
		var f: VoxelFragment = w.world.tear_box(Transform3D(Basis(), at), Vector3.ONE, 250)
		check(f != null, "%s tears" % n)
		if f:
			var density: float = f.get_mass() / f.get_volume()
			check((density < 1000.0) == FLOATS[n], "%s %s (%.0f kg/m3)" % [n, "floats" if FLOATS[n] else "sinks", density])
	w.world.build_box(Transform3D(Basis(), Vector3(8, 6, 36)), Vector3(2, 2, 2), Mat.FOUNDATION, true)
	check(not w.world.dig_sphere(Vector3(8, 8, 36), 1.5, 254).changed, "the foundation cannot be dug")
	var wood := Vector3(24, 6, 36)
	w.world.build_box(Transform3D(Basis(), wood), Vector3(0.75, 0.75, 0.75), Mat.TIMBER, true)
	await settle(w.world)
	w.world.add_element_sphere(wood, 2.0, {"temperature": 600.0, "fire_strength": 1.0}, 2.0)
	check(await until(5.0, func() -> bool: return w.world.get_chemistry(wood).burning), "timber lights")
	check(await until(20.0, func() -> bool: return w.world.raycast(wood + Vector3(0, 4, 0), Vector3.DOWN, 8.0).get("material", -1) == Mat.CHAR),
		"and leaves char")
