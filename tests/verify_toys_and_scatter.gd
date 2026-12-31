extends SceneTree
## Focused headless verification suite for uniform carryable landmark toys, zero-self-ignition generation,
## modular voxel obstacles, safe organic POI toy scatter, all 9 RigidBody3D toy scenes, and live-world soak.
## Run with: godot --headless --path . --script res://tests/verify_toys_and_scatter.gd

const SEEDS: Array[int] = [1, 7, 42, 108, 999]
const VISIBLE_MIN_SPACING := 13.9
const EXPECTED_QUOTAS := {
	&"island": 2,
	&"ruin_cluster": 2,
	&"ship": 3,
	&"wall": 3,
	&"floating_island": 3,
	&"spire": 4,
}
const SOAK_PHYSICS_FRAMES := 270 ## 4.5 s at 60 Hz with zero player input

var _failures: Array[String] = []
var _checks := 0
var _sections_done := 0
var _started := false


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _run_all() -> void:
	_verify_generator_api()
	_verify_ice_material()
	_verify_no_legacy_landmark()
	_verify_seeds()
	_verify_toy_scenes()
	await _verify_live_world_soak_and_reactions()
	_check(_sections_done == 6,
		"Expected all 6 test sections to complete without aborting, completed %d" % _sections_done)

	if _failures.is_empty():
		print("ALL CHECKS PASSED (%d assertions across %d seeds + live soak)" % [_checks, SEEDS.size()])
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _verify_generator_api() -> void:
	var g := CityTerrainGenerator.new()
	_check(not g.has_method(&"get_challenge_anchors"),
		"CityTerrainGenerator must not expose get_challenge_anchors")
	_sections_done += 1


func _verify_ice_material() -> void:
	var mset: VoxelMaterialSet = Mat.set_()
	_check(mset != null and Mat.ICE < mset.materials.size(), "CityMaterialSet missing Mat.ICE")
	if mset != null and Mat.ICE < mset.materials.size():
		var ice_def: VoxelMaterialDef = mset.materials[Mat.ICE]
		var alb_path := ice_def.albedo.resource_path if ice_def != null and ice_def.albedo != null else ""
		_check(alb_path.ends_with("ice_crack_albedo.png"),
			"Mat.ICE albedo must point to ice_crack_albedo.png, got '%s'" % alb_path)
	_sections_done += 1


func _verify_no_legacy_landmark() -> void:
	_check(not FileAccess.file_exists("res://game/world/landmark.gd"),
		"Legacy res://game/world/landmark.gd must be deleted")
	for script_path: String in [
		"res://game/world/landmarks.gd",
		"res://game/look/atmosphere/poi_atmosphere.gd",
		"res://game/player/exposure.gd",
		"res://game/run/weather.gd",
	]:
		var res := load(script_path)
		_check(res != null, "Consumer script failed to load cleanly: %s" % script_path)
	_sections_done += 1


func _verify_seeds() -> void:
	var obstacle_poi_kinds := {}
	var ice_poi_kinds := {}
	var total_ice_monoliths := 0
	var total_lookout_towers := 0
	var total_hollow_shells := 0
	var total_toys := 0
	var total_landmarks := 0

	for s in SEEDS:
		var g := CityTerrainGenerator.new()
		g.seed = s
		var pois: Array = g.get_pois()
		var spots: Array = g.get_chest_spots()
		_check(not pois.is_empty(), "seed %d: no POIs generated" % s)

		# 0. Legacy Loot drums retired (only &"slab" remains)
		var loot_items: Array[Dictionary] = Loot.deal(g)
		for li: Dictionary in loot_items:
			_check(li.get("what", &"") != &"drum",
				"seed %d: Loot.deal(g) must not contain legacy &'drum' entries" % s)

		# 1. Chest quotas & visible spacing & ICE_MONOLITH encasement
		var counts := {}
		var visible_spots: Array[Vector3] = []
		var all_chests: Array[Vector3] = []
		var timber_chests: Array[Vector3] = []
		for spot_v in spots:
			var spot: Dictionary = spot_v
			var poi_idx := int(spot.get("poi_index", -1))
			var at: Vector3 = spot.get("at", Vector3.ZERO)
			var lock_mode := int(spot.get("lock_mode", 0))
			all_chests.append(at)
			if g.get_material(at + Vector3.DOWN * 0.35, 0.5) == Mat.TIMBER:
				timber_chests.append(at)
			if poi_idx >= 0:
				counts[poi_idx] = int(counts.get(poi_idx, 0)) + 1
			if lock_mode != 1:
				visible_spots.append(at)
			if lock_mode == 2:
				total_ice_monoliths += 1
				var probe_low := at + Vector3.UP * 0.5
				var probe_mid := at + Vector3.UP * 1.0
				var solid_low := g.is_solid(probe_low)
				var mat_low := g.get_material(probe_low, 0.5)
				var solid_mid := g.is_solid(probe_mid)
				var mat_mid := g.get_material(probe_mid, 0.5)
				_check(solid_low and mat_low == Mat.ICE and solid_mid and mat_mid == Mat.ICE,
					"seed %d: ICE_MONOLITH at %s not encased in solid Mat.ICE (low=%s/%d mid=%s/%d)" % [
						s, str(at), str(solid_low), mat_low, str(solid_mid), mat_mid])
				if poi_idx >= 0 and poi_idx < pois.size():
					var pk: StringName = (pois[poi_idx] as Dictionary).get("kind", &"")
					ice_poi_kinds[pk] = true
					_mark_obstacle(obstacle_poi_kinds, &"ICE_MONOLITH", pk)
			elif poi_idx >= 0 and poi_idx < pois.size():
				var pk2: StringName = (pois[poi_idx] as Dictionary).get("kind", &"")
				var yaw := float(spot.get("yaw", 0.0))
				var detected := _classify_open_obstacle(g, at, yaw)
				if detected == &"LOOKOUT_TOWER":
					total_lookout_towers += 1
					_mark_obstacle(obstacle_poi_kinds, detected, pk2)
				elif detected == &"HOLLOW_SHELL":
					total_hollow_shells += 1
					_mark_obstacle(obstacle_poi_kinds, detected, pk2)
					var fwd_sh := Vector3(sin(yaw), 0.0, cos(yaw))
					for z_off: float in [2.2, 2.45, 2.7]:
						var gp := at + fwd_sh * z_off + Vector3.UP * 1.35
						var g_solid := g.is_solid(gp)
						var g_mat := g.get_material(gp, 0.5)
						_check(g_solid and g_mat == Mat.GLASS,
							"seed %d: HOLLOW_SHELL doorway glass gap at z_off=%.2f (%s) solid=%s mat=%d" % [
								s, z_off, str(gp), str(g_solid), g_mat])

		for i in visible_spots.size():
			for j in range(i + 1, visible_spots.size()):
				var d := visible_spots[i].distance_to(visible_spots[j])
				_check(d >= VISIBLE_MIN_SPACING,
					"seed %d: visible chests too close (%.2f m < %.2f m) at %s / %s" % [
						s, d, VISIBLE_MIN_SPACING, str(visible_spots[i]), str(visible_spots[j])])

		for poi_idx in pois.size():
			var pk: StringName = (pois[poi_idx] as Dictionary).get("kind", &"")
			if EXPECTED_QUOTAS.has(pk):
				var want := int(EXPECTED_QUOTAS[pk])
				var got := int(counts.get(poi_idx, 0))
				_check(got == want,
					"seed %d: POI %d (%s) chest quota mismatch got=%d want=%d" % [s, poi_idx, String(pk), got, want])

		# 2. Landmarks.deal(g) invariants
		var lms: Array[Dictionary] = Landmarks.deal(g)
		total_landmarks += lms.size()
		_check(not lms.is_empty(), "seed %d: Landmarks.deal returned no landmarks" % s)
		var all_lms: Array[Vector3] = []
		var hazard_lms: Array[Vector3] = []
		for lm: Dictionary in lms:
			var lmk: StringName = lm.get("kind", &"")
			var lmat: Vector3 = lm.at
			all_lms.append(lmat)
			if ToyProps.HAZARD_LANDMARKS.has(lmk):
				hazard_lms.append(lmat)
			_check(Landmarks.SCENES.has(lmk), "seed %d: unknown landmark kind %s" % [s, String(lmk)])
			_check(lmat.y >= Landmarks.DRY_MIN_Y - 0.01,
				"seed %d: landmark %s not dry at %s" % [s, String(lmk), str(lmat)])
			for c: Vector3 in all_chests:
				var dc := lmat.distance_to(c)
				_check(dc >= Landmarks.CHEST_SPACING,
					"seed %d: landmark %s at %s too close to chest at %s (%.2f m < %.2f m)" % [
						s, String(lmk), str(lmat), str(c), dc, Landmarks.CHEST_SPACING])

		# 3. ToyProps.deal(g) invariants
		var toys: Array[Dictionary] = ToyProps.deal(g)
		total_toys += toys.size()
		_check(not toys.is_empty(), "seed %d: ToyProps.deal returned no toys" % s)

		for i in toys.size():
			var a: Dictionary = toys[i]
			var ka: StringName = a.kind
			var pa: Vector3 = a.at

			_check(ToyProps.is_footing_safe_for(g, ka, pa),
				"seed %d: footing unsafe for %s at %s" % [s, String(ka), str(pa)])

			for lm_at in all_lms:
				var dlm_h := Vector2(pa.x - lm_at.x, pa.z - lm_at.z).length()
				_check(dlm_h >= ToyProps.MIN_SPACING,
					"seed %d: toy %s at %s too close horizontally to Landmark at %s (%.2f m < %.2f m)" % [
						s, String(ka), str(pa), str(lm_at), dlm_h, ToyProps.MIN_SPACING])

			if ka == &"spark_box":
				_check(not _has_forbidden_upper_walls(g, pa, ToyProps.SPARK_FORBIDDEN),
					"seed %d: spark_box near solid steel wall at terminal height %s" % [s, str(pa)])
			elif ka == &"brazier":
				_check(not _has_forbidden_upper_walls(g, pa, ToyProps.BRAZIER_FORBIDDEN),
					"seed %d: brazier near solid flammable/meltable wall at bowl height %s" % [s, str(pa)])
				for tc in timber_chests:
					if absf(pa.y - tc.y) <= 8.0:
						var dtc := Vector2(pa.x - tc.x, pa.z - tc.z).length()
						_check(dtc >= ToyProps.TIMBER_CHEST_SPACING,
							"seed %d: brazier at %s too close horizontally to timber chest/tower at %s (%.2f m < %.2f m)" % [
								s, str(pa), str(tc), dtc, ToyProps.TIMBER_CHEST_SPACING])
			elif ka == &"fuel_drum":
				_check(not _has_forbidden_in_ring(g, pa, ToyProps.FUEL_FORBIDDEN),
					"seed %d: fuel_drum near char/fuel at %s" % [s, str(pa)])
				for lm_at in hazard_lms:
					var dl := pa.distance_to(lm_at)
					_check(dl >= ToyProps.REACTIVE_SAFE_DIST,
						"seed %d: fuel_drum at %s too close to hazard Landmark at %s (%.2f m < %.2f m)" % [
							s, str(pa), str(lm_at), dl, ToyProps.REACTIVE_SAFE_DIST])

			for j in range(i + 1, toys.size()):
				var b: Dictionary = toys[j]
				var kb: StringName = b.kind
				var pb: Vector3 = b.at
				var dh := Vector2(pa.x - pb.x, pa.z - pb.z).length()
				_check(dh >= ToyProps.MIN_SPACING,
					"seed %d: toys %s & %s too close horizontally (%.2f m < %.2f m) at %s / %s" % [
						s, String(ka), String(kb), dh, ToyProps.MIN_SPACING, str(pa), str(pb)])
				var reactive_pair := (ka == &"fuel_drum" and (kb == &"brazier" or kb == &"spark_box")) \
					or (kb == &"fuel_drum" and (ka == &"brazier" or ka == &"spark_box"))
				if reactive_pair:
					var d3 := pa.distance_to(pb)
					_check(d3 >= ToyProps.REACTIVE_SAFE_DIST,
						"seed %d: reactive pair %s & %s too close (%.2f m < %.2f m) at %s / %s" % [
							s, String(ka), String(kb), d3, ToyProps.REACTIVE_SAFE_DIST, str(pa), str(pb)])

		# 4. Anchor Island safe 3-toy set
		var anchor_idx := _find_anchor_island(pois)
		_check(anchor_idx >= 0, "seed %d: no anchor island found" % s)
		if anchor_idx >= 0:
			var abox: AABB = (pois[anchor_idx] as Dictionary).aabb
			var anchor_toys := {}
			for e: Dictionary in toys:
				if abox.has_point(e.at):
					anchor_toys[e.kind] = e.at
			for req: StringName in [&"brazier", &"rubber_pad", &"fuel_drum"]:
				_check(anchor_toys.has(req),
					"seed %d: anchor island missing %s (found %s)" % [s, String(req), str(anchor_toys.keys())])
			if anchor_toys.has(&"brazier") and anchor_toys.has(&"fuel_drum"):
				var bf := (anchor_toys[&"brazier"] as Vector3).distance_to(anchor_toys[&"fuel_drum"] as Vector3)
				_check(bf >= ToyProps.REACTIVE_SAFE_DIST,
					"seed %d: anchor brazier & fuel_drum too close (%.2f m < %.2f m)" % [s, bf, ToyProps.REACTIVE_SAFE_DIST])

	var any_poi_kinds := {}
	for k in obstacle_poi_kinds.keys():
		var kinds: Dictionary = obstacle_poi_kinds[k]
		for pk in kinds.keys():
			any_poi_kinds[pk] = true
		_check(kinds.size() >= 2,
			"obstacle %s only appeared on %d POI archetype(s): %s" % [String(k), kinds.size(), str(kinds.keys())])
	_check(any_poi_kinds.size() >= 3,
		"modular obstacles appeared on only %d POI archetype(s): %s" % [any_poi_kinds.size(), str(any_poi_kinds.keys())])

	print("Seeds summary: total_landmarks=%d, total_toys=%d, ice_monoliths=%d (%s), lookout_towers=%d, hollow_shells=%d, obstacle_poi_kinds=%s" % [
		total_landmarks, total_toys, total_ice_monoliths, str(ice_poi_kinds.keys()),
		total_lookout_towers, total_hollow_shells, str(any_poi_kinds.keys())])
	_sections_done += 1


func _mark_obstacle(map: Dictionary, obs: StringName, pk: StringName) -> void:
	if not map.has(obs):
		map[obs] = {}
	(map[obs] as Dictionary)[pk] = true


func _classify_open_obstacle(g: CityTerrainGenerator, at: Vector3, yaw: float) -> StringName:
	if g.get_material(at + Vector3.DOWN * 0.25, 0.5) == Mat.TIMBER:
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		var right := Vector3(fwd.z, 0.0, -fwd.x)
		var posts := 0
		for sx: float in [-0.825, 0.825]:
			for sz: float in [-0.825, 0.825]:
				var p: Vector3 = at + right * sx + fwd * sz + Vector3.DOWN * 2.5
				if g.is_solid(p) and g.get_material(p, 0.5) == Mat.TIMBER:
					posts += 1
		if posts == 4:
			return &"LOOKOUT_TOWER"

	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var floor_mat := g.get_material(at + Vector3.DOWN * 0.35, 0.5)
	if floor_mat == Mat.CONCRETE or floor_mat == Mat.BRICK:
		var glass_door := at + fwd * 2.6 + Vector3.UP * 1.35
		var back_wall := at - fwd * 2.4 + Vector3.UP * 1.7
		var interior := at + Vector3.UP * 1.5
		if not g.is_solid(interior) and g.is_solid(glass_door) and g.get_material(glass_door, 0.5) == Mat.GLASS \
				and g.is_solid(back_wall):
			return &"HOLLOW_SHELL"
	return &""


func _has_forbidden_upper_walls(g: CityTerrainGenerator, p: Vector3, forbidden: Array[int]) -> bool:
	for h: float in [0.45, 1.05]:
		var center_probe := Vector3(p.x, p.y + h, p.z)
		if g.is_solid(center_probe) and forbidden.has(g.get_material(center_probe, 0.5)):
			return true
		for r: float in [ToyProps.INNER_PROBE_RADIUS, ToyProps.MATERIAL_PROBE_RADIUS]:
			for k in 8:
				var ang := TAU * float(k) / 8.0
				var probe := Vector3(p.x + cos(ang) * r, p.y + h, p.z + sin(ang) * r)
				if g.is_solid(probe) and forbidden.has(g.get_material(probe, 0.5)):
					return true
	return false


func _has_forbidden_in_ring(g: CityTerrainGenerator, p: Vector3, forbidden: Array[int]) -> bool:
	if forbidden.has(g.get_material(p + Vector3.DOWN * 0.25, 0.5)):
		return true
	if forbidden.has(g.get_material(p + Vector3.UP * 0.25, 0.5)):
		return true
	for r: float in [ToyProps.INNER_PROBE_RADIUS, ToyProps.MATERIAL_PROBE_RADIUS]:
		for k in 8:
			var ang := TAU * float(k) / 8.0
			var ox := cos(ang) * r
			var oz := sin(ang) * r
			if forbidden.has(g.get_material(Vector3(p.x + ox, p.y - 0.25, p.z + oz), 0.5)):
				return true
			if forbidden.has(g.get_material(Vector3(p.x + ox, p.y + 0.5, p.z + oz), 0.5)):
				return true
	return false


func _find_anchor_island(pois: Array) -> int:
	var best_idx := -1
	var best_dist := INF
	for i in pois.size():
		var poi: Dictionary = pois[i]
		if poi.get("kind", &"") != &"island":
			continue
		var c: Vector3 = (poi.aabb as AABB).get_center()
		var d := Vector2(c.x, c.z).length()
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _find_nearest_poi_of_kind(pois: Array, want_kind: StringName) -> int:
	var best_idx := -1
	var best_dist := INF
	for i in pois.size():
		var poi: Dictionary = pois[i]
		if poi.get("kind", &"") != want_kind:
			continue
		var c: Vector3 = (poi.aabb as AABB).get_center()
		var d := Vector2(c.x, c.z).length()
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _verify_toy_scenes() -> void:
	_check(ToyProps.SCENES.size() == 5,
		"expected 5 scatter toy scenes in ToyProps.SCENES, got %d" % ToyProps.SCENES.size())
	_check(Landmarks.SCENES.size() == 4,
		"expected 4 landmark toy scenes in Landmarks.SCENES, got %d" % Landmarks.SCENES.size())

	var dummy_city := CityWorld.new()
	dummy_city.bodies = Bodies.new()

	var chem_probe := ChemBody.new()
	root.add_child(chem_probe)
	var expected_mask := 1 | ToyProp.BODY_LAYER
	_check(chem_probe._ray.collision_mask == expected_mask,
		"ChemBody._ray.collision_mask expected %d (1 | ToyProp.BODY_LAYER), got %d" % [
			expected_mask, chem_probe._ray.collision_mask])
	chem_probe.free()

	# Check all 9 ToyProp scenes (5 scatter + 4 landmark)
	var all_scenes: Array[Dictionary] = []
	for kind: StringName in ToyProps.SCENES.keys():
		all_scenes.append({"kind": kind, "scene": ToyProps.SCENES[kind], "landmark": false})
	for kind: StringName in Landmarks.SCENES.keys():
		all_scenes.append({"kind": kind, "scene": Landmarks.SCENES[kind], "landmark": true})

	for entry: Dictionary in all_scenes:
		var kind: StringName = entry.kind
		var packed := entry.scene as PackedScene
		var is_lm := bool(entry.landmark)
		_check(packed != null, "scene %s failed to load" % String(kind))
		if packed == null:
			continue
		var inst := packed.instantiate()
		_check(inst is RigidBody3D, "scene %s root is not RigidBody3D" % String(kind))
		_check(inst is ToyProp, "scene %s root is not ToyProp" % String(kind))
		if not (inst is ToyProp):
			inst.free()
			continue
		var toy := inst as ToyProp
		var has_root_col := false
		for child in toy.get_children():
			if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
				has_root_col = true
				break
		_check(has_root_col, "scene %s missing root CollisionShape3D with shape" % String(kind))

		var siphon := toy.get_node_or_null(^"SiphonArea") as Area3D
		_check(siphon != null, "scene %s missing SiphonArea" % String(kind))
		if siphon != null:
			_check(siphon.collision_layer == ToyProp.SIPHON_LAYER and siphon.collision_mask == 0,
				"scene %s SiphonArea expected layer=%d mask=0 got layer=%d mask=%d" % [
					String(kind), ToyProp.SIPHON_LAYER, siphon.collision_layer, siphon.collision_mask])

		_check(toy.get_node_or_null(^"Visual") != null, "scene %s missing Visual node" % String(kind))
		_check(toy.get_node_or_null(^"Vfx") != null, "scene %s missing Vfx node" % String(kind))

		# Verify proxy mode disables physics and collision.
		root.add_child(toy)
		toy.setup(dummy_city, Vector3.FORWARD, true)
		_check(toy.freeze == true, "scene %s proxy mode must set freeze == true" % String(kind))
		_check(toy.collision_layer == 0, "scene %s proxy mode must set collision_layer == 0" % String(kind))

		# Verify landmark-tier unlimited scoops (6 consecutive siphons without depleting).
		if is_lm:
			_check(toy.max_scoops < 0 and toy.has_unlimited_scoops(),
				"landmark scene %s must have max_scoops < 0 (unlimited scoops)" % String(kind))
			toy.setup(dummy_city, Vector3.FORWARD, false)
			for n in 6:
				var payload := toy.siphon_scoop()
				_check(not payload.is_empty() and int(payload.get("amount", 0)) > 0,
					"landmark scene %s siphon #%d returned empty payload" % [String(kind), n + 1])
			_check(not toy.depleted and toy.can_siphon(),
				"landmark scene %s must not deplete after 6 siphons" % String(kind))
		toy.free()

	# CampfireToy: lit/unlit mesh swap + refuses siphon when extinguished.
	var campfire := (Landmarks.SCENES[&"embers"] as PackedScene).instantiate() as CampfireToy
	root.add_child(campfire)
	campfire.setup(dummy_city, Vector3.FORWARD, false)
	_check(campfire.lit_model != null and campfire.unlit_model != null,
		"CampfireToy must have Visual/LitModel and Visual/UnlitModel")
	_check(campfire.can_siphon() and campfire.lit_model.visible and not campfire.unlit_model.visible,
		"CampfireToy must start lit with LitModel visible and siphon enabled")
	campfire.lit = false
	_check(not campfire.can_siphon() and campfire.siphon_scoop().is_empty(),
		"CampfireToy must refuse siphoning when lit == false")
	_check(not campfire.lit_model.visible and campfire.unlit_model.visible,
		"CampfireToy must swap to UnlitModel when lit == false")
	campfire.lit = true
	_check(campfire.can_siphon() and campfire.lit_model.visible and not campfire.unlit_model.visible,
		"CampfireToy must restore LitModel and siphoning when relit")
	campfire.free()

	# ShipBoilerToy exports.
	var boiler := (Landmarks.SCENES[&"boiler"] as PackedScene).instantiate() as ShipBoilerToy
	_check(boiler.windproof == true, "ShipBoilerToy must be windproof == true")
	_check(is_equal_approx(boiler.geyser_scale, 1.0), "ShipBoilerToy geyser_scale must be 1.0")
	boiler.free()

	# IceCoreToy exports.
	var ice := (Landmarks.SCENES[&"cryo"] as PackedScene).instantiate() as IceCoreToy
	_check(ice.buoyant == true, "IceCoreToy must be buoyant == true")
	_check(ice.flare_shade_immune == true, "IceCoreToy must be flare_shade_immune == true")
	_check(ice.shatter_on_blast == false and ice.shatter_on_impact == false,
		"IceCoreToy must set shatter_on_blast == false and shatter_on_impact == false")
	ice.free()

	# BlazingBrazier refuses fire siphon when lit == false.
	var brazier := (ToyProps.SCENES[&"brazier"] as PackedScene).instantiate() as BlazingBrazier
	root.add_child(brazier)
	brazier.setup(dummy_city, Vector3.FORWARD, false)
	_check(brazier.can_siphon(), "BlazingBrazier should allow siphon when lit == true")
	brazier.lit = false
	_check(not brazier.can_siphon(), "BlazingBrazier must refuse siphon when lit == false")
	_check(brazier.siphon_scoop().is_empty(), "BlazingBrazier.siphon_scoop() must return {} when lit == false")
	brazier.free()

	# FuelDrumToy starts inert and fuses cleanly on ignite(0.6).
	var drum := (ToyProps.SCENES[&"fuel_drum"] as PackedScene).instantiate() as FuelDrumToy
	root.add_child(drum)
	drum.setup(dummy_city, Vector3.FORWARD, false)
	_check(not drum.is_fusing(), "FuelDrumToy must start inert (not is_fusing())")
	drum.ignite(0.6)
	_check(drum.is_fusing(), "FuelDrumToy must enter fusing state on ignite(0.6)")
	drum.free()

	# RubberBumperToy reports Mat.RUBBER via Surface.read() and charges via charge().
	var pad := (ToyProps.SCENES[&"rubber_pad"] as PackedScene).instantiate() as RubberBumperToy
	root.add_child(pad)
	pad.setup(dummy_city, Vector3.FORWARD, false)
	var surf := Surface.read(dummy_city, pad, 0, pad.global_position)
	_check(int(surf.get("material", -1)) == Mat.RUBBER,
		"RubberBumperToy Surface.read() expected Mat.RUBBER (%d) got %d" % [Mat.RUBBER, int(surf.get("material", -1))])
	_check(not pad.is_charged(), "RubberBumperToy must start uncharged")
	pad.charge()
	_check(pad.is_charged(), "RubberBumperToy must report is_charged() after charge()")
	pad.free()

	dummy_city.bodies.free()
	dummy_city.free()
	_sections_done += 1


func _verify_live_world_soak_and_reactions() -> void:
	var city_scene := load("res://game/world/city_world.tscn") as PackedScene
	_check(city_scene != null, "Failed to load res://game/world/city_world.tscn")
	if city_scene == null:
		return
	var city := city_scene.instantiate() as CityWorld
	city.run_seed = 42
	root.add_child(city)

	var exploded_count := [0]
	city.world.exploded.connect(func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		exploded_count[0] = int(exploded_count[0]) + 1)

	var pois: Array = city.generator.get_pois()
	var anchor_idx := _find_anchor_island(pois)
	var ship_idx := _find_nearest_poi_of_kind(pois, &"ship")
	_check(anchor_idx >= 0 and ship_idx >= 0, "seed 42 missing anchor island or ship for live soak")
	if anchor_idx < 0 or ship_idx < 0:
		city.free()
		return

	var anchor_aabb: AABB = (pois[anchor_idx] as Dictionary).aabb
	var ship_aabb: AABB = (pois[ship_idx] as Dictionary).aabb

	# Place dummy player+VoxelViewer probes covering Anchor Island and nearest Ship (strictly within Loot.NEAR).
	var probes: Array[Node3D] = []
	var probe_positions: Array[Vector3] = [anchor_aabb.get_center(), ship_aabb.get_center()]
	for lm: Dictionary in city.landmarks.plan:
		var at: Vector3 = lm.at
		if anchor_aabb.grow(2.0).has_point(at) or ship_aabb.grow(2.0).has_point(at):
			probe_positions.append(at)
	for tp: Dictionary in city.toy_props.plan:
		var at: Vector3 = tp.at
		if anchor_aabb.grow(2.0).has_point(at) or ship_aabb.grow(2.0).has_point(at):
			probe_positions.append(at)

	for i in probe_positions.size():
		var pnode := Node3D.new()
		pnode.position = probe_positions[i]
		pnode.add_to_group(&"player")
		var viewer := VoxelViewer.new()
		viewer.view_distance = 64.0
		pnode.add_child(viewer)
		root.add_child(pnode)
		probes.append(pnode)

	# Wait for Anchor Island + Ship landmark/scatter toys to spawn AND unfreeze on live collision terrain.
	var anchor_campfire: CampfireToy = null
	var ship_boiler: ShipBoilerToy = null
	var spawned_drums: Array[FuelDrumToy] = []
	var ready_ok := false
	for _frame in 400:
		await physics_frame
		city.landmarks._process(0.6)
		city.toy_props._process(0.6)
		anchor_campfire = null
		ship_boiler = null
		for child in city.landmarks.get_children():
			if child is CampfireToy and anchor_aabb.grow(4.0).has_point((child as Node3D).global_position):
				anchor_campfire = child as CampfireToy
			elif child is ShipBoilerToy and ship_aabb.grow(4.0).has_point((child as Node3D).global_position):
				ship_boiler = child as ShipBoilerToy
		spawned_drums.clear()
		for node in get_nodes_in_group(&"fuel_drum_toy"):
			if node is FuelDrumToy:
				var d := node as FuelDrumToy
				if anchor_aabb.grow(4.0).has_point(d.global_position) or ship_aabb.grow(4.0).has_point(d.global_position):
					spawned_drums.append(d)
		var all_live := anchor_campfire != null and not anchor_campfire.freeze \
			and ship_boiler != null and not ship_boiler.freeze \
			and not spawned_drums.is_empty() \
			and spawned_drums.all(func(d: FuelDrumToy) -> bool: return not d.freeze)
		if all_live:
			ready_ok = true
			break

	_check(ready_ok, "Live soak setup timed out waiting for Anchor Island + Ship chunks & toys (campfire=%s boiler=%s drums=%d)" % [
		str(anchor_campfire != null), str(ship_boiler != null), spawned_drums.size()])

	if ready_ok:
		# Advance live physics + voxel chemistry for 4.5 s with zero player input.
		for _f in SOAK_PHYSICS_FRAMES:
			await physics_frame

		var anchor_burn := city.world.get_burning_points(anchor_aabb.grow(6.0), 16)
		var ship_burn := city.world.get_burning_points(ship_aabb.grow(6.0), 16)
		_check(anchor_burn.is_empty(),
			"Anchor Island self-ignited during 4.5 s live soak (%d burning voxels, first=%s)" % [
				anchor_burn.size(), str(anchor_burn[0]) if not anchor_burn.is_empty() else ""])
		_check(ship_burn.is_empty(),
			"Ship self-ignited during 4.5 s live soak (%d burning voxels, first=%s)" % [
				ship_burn.size(), str(ship_burn[0]) if not ship_burn.is_empty() else ""])
		_check(int(exploded_count[0]) == 0,
			"Live soak suffered %d explosion(s) without player input" % int(exploded_count[0]))
		for d: FuelDrumToy in spawned_drums:
			_check(is_instance_valid(d) and not d.depleted and not d.is_fusing(),
				"Spawned FuelDrumToy unexpectedly fused or depleted during 4.5 s live soak")
		_check(is_instance_valid(anchor_campfire) and anchor_campfire.is_lit(),
			"Anchor CampfireToy must remain lit and intact during 4.5 s live soak")
		_check(is_instance_valid(ship_boiler) and ship_boiler.is_lit(),
			"Ship ShipBoilerToy must remain lit and intact during 4.5 s live soak")

		# Positive intentional reaction #1: moving CampfireToy next to a FuelDrumToy triggers its fuse!
		var test_drum: FuelDrumToy = spawned_drums[0]
		anchor_campfire.freeze = true
		anchor_campfire.global_position = test_drum.global_position + Vector3(0.9, 0.0, 0.0)
		for _f in 45:
			await physics_frame
		_check(is_instance_valid(test_drum) and test_drum.is_fusing(),
			"Moving CampfireToy within 1.0 m of FuelDrumToy must intentionally trigger drum.is_fusing()")

		# Positive intentional reaction #2: PoiAtmosphere live landmark sync (move, extinguish, free) without errors.
		var atmo := PoiAtmosphere.new()
		atmo._city = city
		var cf_idx := -1
		for k in city.landmarks._live.keys():
			if city.landmarks._live[k] == anchor_campfire:
				cf_idx = int(k)
				break
		_check(cf_idx >= 0, "Could not locate plan_idx for live Anchor CampfireToy")
		if cf_idx >= 0:
			var anchor := {"kind": PoiAtmosphere.SmokeKind.EMBERS, "plan_idx": cf_idx, "pos": Vector3.ZERO, "dead": false, "paused": false}
			atmo._smoke_anchors.append(anchor)
			atmo._sync_live_landmarks()
			_check((anchor.pos as Vector3).distance_to(anchor_campfire.global_position) < 0.05 and not bool(anchor.paused),
				"PoiAtmosphere must track live CampfireToy position while lit")
			anchor_campfire.lit = false
			atmo._sync_live_landmarks()
			_check(bool(anchor.paused), "PoiAtmosphere must pause smoke anchor when CampfireToy is extinguished")
			anchor_campfire.free()
			atmo._sync_live_landmarks()
			_check(bool(anchor.dead), "PoiAtmosphere must mark smoke anchor dead when live CampfireToy is freed")
		atmo.free()

		# Disarm test_drum before floating cryo tests so it doesn't blow up during later frames.
		if is_instance_valid(test_drum):
			test_drum.free()

	# Positive intentional reaction #3: Floating IceCoreToy freezes one SeaIce crust, lifts cleanly onto it,
	# respects the budget guard, and backs off when crust() returns null.
	var open_water := Vector3(18.0, city.flood.level - 0.35, 18.0)
	var float_ice := (Landmarks.SCENES[&"cryo"] as PackedScene).instantiate() as IceCoreToy
	float_ice.position = open_water
	root.add_child(float_ice)
	float_ice.setup(city, Vector3.FORWARD, false)
	for _f in 12:
		await physics_frame
	_check(not float_ice.freeze, "Floating IceCoreToy on open floodwater must remain unfrozen")
	_check(city.sea_ice.has_crust_near(float_ice.global_position, IceCoreToy.FLOE_CHECK_RADIUS),
		"Floating IceCoreToy must freeze a SeaIce crust on open floodwater")
	_check(float_ice.global_basis.y.y >= 0.85 and float_ice.global_position.y >= city.flood.level + SeaIce.HALF_THICK - 0.15,
		"IceCoreToy must ride cleanly upright on its spawned SeaIce slab without depenetration kick (up.y=%.2f pos.y=%.2f flood=%.2f)" % [
			float_ice.global_basis.y.y, float_ice.global_position.y, city.flood.level])
	var crusts_before := city.sea_ice._crusts.size()
	float_ice._ice_cd = 0.0
	float_ice._on_floating(0.35, 0.016)
	var crusts_after := city.sea_ice._crusts.size()
	_check(crusts_after == crusts_before,
		"IceCoreToy must not stack overlapping SeaIce slabs when has_crust_near is true (before=%d after=%d)" % [
			crusts_before, crusts_after])
	# Verify retry backoff when crust() returns null (e.g. Bodies unavailable / capped).
	var saved_bodies := city.bodies
	city.bodies = null
	float_ice.global_position = Vector3(-18.0, city.flood.level - 0.35, -18.0)
	float_ice._ice_cd = 0.0
	float_ice._on_floating(0.35, 0.016)
	city.bodies = saved_bodies
	_check(float_ice._ice_cd >= IceCoreToy.FLOE_RETRY_COOLDOWN - 0.01,
		"IceCoreToy must apply retry backoff when SeaIce.crust() returns null (got _ice_cd=%.2f)" % float_ice._ice_cd)
	float_ice.free()

	# Positive intentional reaction #4 (Review Focus #1): Dry-edge &'cryo' stays dry until flood > at.y,
	# then floats upward with floodwater and spawns unfrozen over deep water.
	var cryo_idx := -1
	for i in city.landmarks.plan.size():
		var e: Dictionary = city.landmarks.plan[i]
		if e.kind == &"cryo" and city.landmarks._proxies.has(i):
			cryo_idx = i
			break
	_check(cryo_idx >= 0, "Expected at least one unvisited &'cryo' proxy in seed 42")
	if cryo_idx >= 0:
		var init_at: Vector3 = (city.landmarks.plan[cryo_idx] as Dictionary).at
		# Dry-edge check: flood at init_at.y - 0.3 must NOT trigger floating_cryo bypass when unmeshed.
		city.flood.level = init_at.y - 0.3
		var dry_probe := Node3D.new()
		dry_probe.position = init_at + Vector3(6.0, 0.0, 0.0)
		dry_probe.add_to_group(&"player")
		root.add_child(dry_probe)
		city.landmarks._process(0.6)
		_check(city.landmarks.live_toy(cryo_idx) == null and city.landmarks._proxies.has(cryo_idx),
			"Dry-edge &'cryo' (flood = at.y - 0.3) must wait for terrain collision instead of spawning submerged")
		dry_probe.free()

		var high_flood := init_at.y + 5.0
		city.flood.level = high_flood
		city.landmarks._process(0.6)
		_check(city.landmarks._proxies.has(cryo_idx),
			"Unvisited &'cryo' proxy must NOT be flood-deleted when flood rises above Seawall")
		if city.landmarks._proxies.has(cryo_idx):
			var cproxy := city.landmarks._proxies[cryo_idx] as Node3D
			var updated_at: Vector3 = (city.landmarks.plan[cryo_idx] as Dictionary).at
			_check(cproxy.position.y >= high_flood - 0.05 and updated_at.y >= high_flood - 0.05,
				"Unvisited &'cryo' proxy must float upward with flood.level (proxy.y=%.2f plan.y=%.2f flood=%.2f)" % [
					cproxy.position.y, updated_at.y, high_flood])
		# Approach within Loot.NEAR without waiting for underwater ground collision.
		var cryo_probe := Node3D.new()
		cryo_probe.position = (city.landmarks.plan[cryo_idx] as Dictionary).at + Vector3(6.0, 0.0, 0.0)
		cryo_probe.add_to_group(&"player")
		root.add_child(cryo_probe)
		probes.append(cryo_probe)
		city.landmarks._process(0.6)
		await physics_frame
		await physics_frame
		var live_cryo := city.landmarks.live_toy(cryo_idx)
		_check(live_cryo is IceCoreToy,
			"Unvisited floating &'cryo' must spawn live IceCoreToy at Loot.NEAR over deep water")
		if live_cryo != null:
			_check(not live_cryo.freeze,
				"Spawned floating IceCoreToy over deep floodwater must not freeze waiting for underwater ground")
			_check(absf(live_cryo.global_position.y - high_flood) <= 1.2,
				"Spawned floating IceCoreToy must sit near flood surface (y=%.2f flood=%.2f)" % [
					live_cryo.global_position.y, high_flood])

	for pnode in probes:
		if is_instance_valid(pnode):
			pnode.free()
	city.free()
	_sections_done += 1
