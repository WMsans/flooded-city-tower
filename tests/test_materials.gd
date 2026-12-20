# tests/run.sh materials
# The city's material set: ids, hardness tiers, physical props, buoyancy, refining, and core chemistry reactions.
extends TestLib

const FLOATS := {
	"TIMBER": true, "RUBBER": true, "FOAM": true, "OVERGROWTH": true,
	"FOLIAGE": true, "SNOW": true, "GLASS": false,
	"CONCRETE": false, "STEEL": false, "RUBBLE": false,
	"BRICK": false, "ROCK": false, "SAND": false, "RUSTED_STEEL": false,
	"MOSS_STONE": false, "CLIFF_ROCK": false, "WEATHERED_STONE": false,
}

const HARDNESS := {
	"RUBBLE": 1, "BROKEN_CONCRETE": 1, "SAND": 1, "SNOW": 1, "CHAR": 1, "FOAM": 1, "SLUDGE": 1, "OVERGROWTH": 1, "FOLIAGE": 1,
	"TIMBER": 2, "RUBBER": 2, "ICE": 2, "GLASS": 2, "FUEL": 2,
	"CONCRETE": 3, "BRICK": 3, "PERMAFROST": 3, "MOSS_STONE": 3, "WEATHERED_STONE": 3,
	"RUSTED_STEEL": 4, "ROCK": 4, "CLIFF_ROCK": 4,
	"STEEL": 5,
	"FOUNDATION": 255,
}


func _run() -> void:
	var defs := Mat.set_().materials
	check(defs.size() == 25, "25 materials (%d)" % defs.size())
	var consts: Dictionary = (load("res://game/materials/material_ids.gd") as Script).get_script_constant_map()
	var ids := {}
	for n: String in consts:
		if consts[n] is int:
			ids[n] = consts[n]
	check(ids.size() == 25, "25 ids (%d)" % ids.size())
	for n: String in ids:
		check(defs[ids[n]].name.to_upper().replace(" ", "_") == n, "%d is %s" % [ids[n], n])
	check(HARDNESS.size() == 24, "24 solid materials in hardness table")
	for n: String in HARDNESS:
		check(defs[ids[n]].hardness == HARDNESS[n], "%s hardness is %d (got %d)" % [n, HARDNESS[n], defs[ids[n]].hardness])
	check(Mat.REFINE_HEAT > 750.0 and Mat.REFINE_TIME > 0.0, "Mat.REFINE_HEAT (%.0f) and Mat.REFINE_TIME (%.1f) defined" % [Mat.REFINE_HEAT, Mat.REFINE_TIME])
	check(defs[Mat.ICE].friction <= 0.05, "ice friction is slick (%.2f)" % defs[Mat.ICE].friction)
	check(defs[Mat.RUBBER].bounce >= 0.8, "rubber bounce >= 0.8 (%.2f)" % defs[Mat.RUBBER].bounce)
	check(defs[Mat.FOAM].soak == 0.0, "foam does not soak (%.2f)" % defs[Mat.FOAM].soak)
	check(defs[Mat.STEEL].chem_electrical_resistivity >= 0.0 and defs[Mat.STEEL].chem_electrical_resistivity < 10.0, "steel conducts")
	check(defs[Mat.RUSTED_STEEL].chem_electrical_resistivity >= 0.0 and defs[Mat.RUSTED_STEEL].chem_electrical_resistivity < 10.0, "rusted steel conducts")
	check(MatRules.climbable(Mat.BRICK) and not MatRules.climbable(Mat.CONCRETE) and not MatRules.climbable(Mat.STEEL), "brick climbs, concrete and steel do not")
	check(MatRules.fall_tier(Mat.RUBBER) == 0.0 and MatRules.fall_tier(Mat.FOAM) == 0.15 and MatRules.fall_tier(Mat.TIMBER) == 0.6 and MatRules.fall_tier(Mat.ICE) == 1.0 and MatRules.fall_tier(Mat.STEEL) == 1.6, "fall tiers")
	check(MatRules.fall_tier(-1) == MatRules.HARD, "unknown material fall tier defaults to HARD")
	check(MatRules.hardness(Mat.CONCRETE) == 3 and MatRules.hardness(Mat.ICE) == 2 and MatRules.hardness(Mat.GLASS) == 2
		and MatRules.hardness(-1) == 0 and MatRules.hardness(999) == 0,
		"MatRules hardness reads defs with bounds guard (%d, %d, %d, %d, %d)" % [
			MatRules.hardness(Mat.CONCRETE), MatRules.hardness(Mat.ICE), MatRules.hardness(Mat.GLASS),
			MatRules.hardness(-1), MatRules.hardness(999)])
	check(MatRules.scarcity(Mat.RUBBER) == &"scarce" and MatRules.scarcity(Mat.FUEL) == &"scarce", "rubber and oil are scarce")
	check(MatRules.CLIMBABLE.size() == 25 and MatRules.FALL_TIER.size() == 25 and MatRules.SCARCITY.size() == 25, "MatRules covers all 25 materials")
	for m: int in ids.values():
		check(MatRules.scarcity(m) in [&"abundant", &"common", &"localized", &"scarce", &"emergent"], "valid scarcity for mat %d" % m)
	check(defs[Mat.GLASS].density >= 2500.0 and defs[Mat.TIMBER].density == 650.0, "glass sinks, timber floats")
	check(Surface.is_slick({"material": Mat.BRICK, "wetness": 0.3, "oil": 0.0, "frost": 0.0}) and Surface.is_slick({"material": Mat.BRICK, "wetness": 0.0, "oil": 0.2, "frost": 0.0}) and Surface.is_slick({"material": Mat.BRICK, "wetness": 0.0, "oil": 0.0, "frost": 0.3}) and not Surface.is_slick({"material": Mat.BRICK, "wetness": 0.0, "oil": 0.0, "frost": 0.0}), "shedding thresholds")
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

	# Refining: sand -> glass, rusted steel -> steel at >= REFINE_HEAT for REFINE_TIME; timber fire leaves sand as sand.
	var sand_hot := Vector3(38, 14, 16)
	var rusted_hot := Vector3(46, 14, 16)
	var sand_cool := Vector3(38, 14, 26)
	var timber_beside := sand_cool + Vector3(1.5, 0, 0)
	var foam_fire := Vector3(38, 14, 36)
	var steel_plate := Vector3(44, 14, 46)
	var rubber_src := Vector3(34, 14, 46)
	w.world.build_box(Transform3D(Basis(), sand_hot), Vector3(0.75, 0.75, 0.75), Mat.SAND, true)
	w.world.build_box(Transform3D(Basis(), rusted_hot), Vector3(0.75, 0.75, 0.75), Mat.RUSTED_STEEL, true)
	w.world.build_box(Transform3D(Basis(), sand_cool), Vector3(0.75, 0.75, 0.75), Mat.SAND, true)
	w.world.build_box(Transform3D(Basis(), timber_beside), Vector3(0.75, 0.75, 0.75), Mat.TIMBER, true)
	w.world.build_box(Transform3D(Basis(), foam_fire), Vector3(0.75, 0.75, 0.75), Mat.FOAM, true)
	w.world.build_box(Transform3D(Basis(), steel_plate), Vector3(2.5, 0.5, 1.0), Mat.STEEL, true)
	w.world.build_box(Transform3D(Basis(), rubber_src), Vector3(0.75, 0.75, 0.75), Mat.RUBBER, true)
	await settle(w.world)
	var rubber_body: RigidBody3D = w.bodies.tear_box(Transform3D(Basis(), rubber_src), Vector3(0.5, 0.5, 0.5), 250)
	w.world.dig_box(Transform3D(Basis(), rubber_src), Vector3(1.0, 1.0, 1.0), 250, true)
	if rubber_body:
		rubber_body.global_position = steel_plate + Vector3(1.5, 1.0, 0.0)
	await settle(w.world)
	await rest([rubber_body])

	w.world.add_element_sphere(sand_hot, 1.5, {"temperature": Mat.REFINE_HEAT + 50.0}, Mat.REFINE_TIME + 2.0)
	w.world.add_element_sphere(rusted_hot, 1.5, {"temperature": Mat.REFINE_HEAT + 50.0}, Mat.REFINE_TIME + 2.0)
	w.world.add_element_sphere(timber_beside, 1.4, {"temperature": 600.0, "fire_strength": 1.0}, 2.0)
	w.world.add_element_sphere(foam_fire, 1.5, {"temperature": 600.0, "fire_strength": 1.0}, 2.0)
	w.world.add_element_sphere(steel_plate + Vector3(-1.8, 0.0, 0.0), 1.0, {"charge": 1.0}, 2.0, 20.0)

	await wait(1.0)
	check(w.world.get_chemistry(timber_beside).burning, "timber beside sand lights")
	check(not w.world.get_chemistry(foam_fire).burning, "foam in fire does not burn")
	var steel_under_charge: float = w.world.get_chemistry(steel_plate + Vector3(1.5, 0.25, 0.0)).charge
	var rubber_frag: VoxelFragment = w.bodies.fragment_of(rubber_body) if rubber_body else null
	var rubber_charge: float = rubber_frag.get_charge() if rubber_frag else -1.0
	check(steel_under_charge > 0.1, "steel plate conducts charge under rubber (%.2f)" % steel_under_charge)
	check(rubber_charge >= 0.0 and rubber_charge < 0.05, "charged steel plate does not charge rubber laid on it (%.2f)" % rubber_charge)

	await wait(Mat.REFINE_TIME + 1.5)
	var sand_hot_mat := inside_material(w.world, sand_hot)
	var rusted_hot_mat := inside_material(w.world, rusted_hot)
	var foam_fire_mat := inside_material(w.world, foam_fire)
	check(sand_hot_mat == Mat.GLASS, "sand heated >= REFINE_HEAT refines to glass (%d)" % sand_hot_mat)
	check(rusted_hot_mat == Mat.STEEL, "rusted steel heated >= REFINE_HEAT refines to steel (%d)" % rusted_hot_mat)
	check(foam_fire_mat == Mat.FOAM, "foam in fire remains foam (%d)" % foam_fire_mat)

	# Wait until 20 s have elapsed from lighting timber beside sand (already waited 1.0 + 5.5 = 6.5 s).
	await wait(14.0)
	var sand_cool_mat := inside_material(w.world, sand_cool + Vector3(0.25, 0, 0))
	check(sand_cool_mat == Mat.SAND, "timber fire beside sand leaves it sand after 20 s (%d)" % sand_cool_mat)
