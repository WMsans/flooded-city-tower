extends SceneTree
## Focused headless invariant check for Tasks 1-5:
## modular voxel obstacles, safe organic POI toy scatter, and all 5 RigidBody3D toy scenes.
## Run once with: godot --headless --path . --script res://tools/verify_toys_and_scatter.gd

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

var _failures: Array[String] = []
var _checks := 0


var _ran := false


func _process(_dt: float) -> bool:
	if _ran:
		return true
	_ran = true
	_verify_generator_api()
	_verify_seeds()
	_verify_toy_scenes()

	if _failures.is_empty():
		print("ALL CHECKS PASSED (%d assertions across %d seeds)" % [_checks, SEEDS.size()])
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)
	return true


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _verify_generator_api() -> void:
	var g := CityTerrainGenerator.new()
	_check(not g.has_method(&"get_challenge_anchors"),
		"CityTerrainGenerator must not expose get_challenge_anchors")


func _verify_seeds() -> void:
	var obstacle_poi_kinds := {} # obstacle_label -> Dictionary(poi_kind -> true)
	var ice_poi_kinds := {}
	var total_ice_monoliths := 0
	var total_lookout_towers := 0
	var total_hollow_shells := 0
	var total_toys := 0

	for s in SEEDS:
		var g := CityTerrainGenerator.new()
		g.seed = s
		var pois: Array = g.get_pois()
		var spots: Array = g.get_chest_spots()
		_check(not pois.is_empty(), "seed %d: no POIs generated" % s)

		# 1. Chest quotas & visible spacing & ICE_MONOLITH encasement
		var counts := {}
		var visible_spots: Array[Vector3] = []
		var timber_chests: Array[Vector3] = []
		for spot_v in spots:
			var spot: Dictionary = spot_v
			var poi_idx := int(spot.get("poi_index", -1))
			var at: Vector3 = spot.get("at", Vector3.ZERO)
			var lock_mode := int(spot.get("lock_mode", 0))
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

		# 2. ToyProps.deal(g) invariants
		var toys: Array[Dictionary] = ToyProps.deal(g)
		total_toys += toys.size()
		_check(not toys.is_empty(), "seed %d: ToyProps.deal returned no toys" % s)

		var hazard_lms: Array[Vector3] = []
		for lm: Dictionary in Landmarks.deal(g):
			var lmk: StringName = lm.get("kind", &"")
			if ToyProps.HAZARD_LANDMARKS.has(lmk):
				hazard_lms.append(lm.at)

		for i in toys.size():
			var a: Dictionary = toys[i]
			var ka: StringName = a.kind
			var pa: Vector3 = a.at

			_check(ToyProps.is_footing_safe_for(g, ka, pa),
				"seed %d: footing unsafe for %s at %s" % [s, String(ka), str(pa)])

			if ka == &"spark_box":
				_check(not _has_forbidden_in_ring(g, pa, ToyProps.SPARK_FORBIDDEN),
					"seed %d: spark_box near steel at %s" % [s, str(pa)])
			elif ka == &"brazier":
				_check(not _has_forbidden_in_ring(g, pa, ToyProps.BRAZIER_FORBIDDEN),
					"seed %d: brazier near flammable/meltable material at %s" % [s, str(pa)])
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
						"seed %d: fuel_drum at %s too close to Landmark at %s (%.2f m < %.2f m)" % [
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

		# 3. Anchor Island safe 3-toy set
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

	# Verify modular obstacles occur across multiple POI archetypes (not locked to a single POI type).
	var any_poi_kinds := {}
	for k in obstacle_poi_kinds.keys():
		var kinds: Dictionary = obstacle_poi_kinds[k]
		for pk in kinds.keys():
			any_poi_kinds[pk] = true
		_check(kinds.size() >= 2,
			"obstacle %s only appeared on %d POI archetype(s): %s" % [String(k), kinds.size(), str(kinds.keys())])
	_check(any_poi_kinds.size() >= 3,
		"modular obstacles appeared on only %d POI archetype(s): %s" % [any_poi_kinds.size(), str(any_poi_kinds.keys())])

	print("Seeds summary: total_toys=%d, ice_monoliths=%d (%s), lookout_towers=%d, hollow_shells=%d, obstacle_poi_kinds=%s" % [
		total_toys, total_ice_monoliths, str(ice_poi_kinds.keys()),
		total_lookout_towers, total_hollow_shells, str(any_poi_kinds.keys())])


func _mark_obstacle(map: Dictionary, obs: StringName, pk: StringName) -> void:
	if not map.has(obs):
		map[obs] = {}
	(map[obs] as Dictionary)[pk] = true


func _classify_open_obstacle(g: CityTerrainGenerator, at: Vector3, yaw: float) -> StringName:
	# LOOKOUT_TOWER: chest on Mat.TIMBER platform at y+6.0 over four timber corner posts at local (±0.825, ±0.825).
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

	# HOLLOW_SHELL: chest on concrete/brick floor with open interior, roof at +3.75 m, and CITY_GLASS front doorway.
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


func _verify_toy_scenes() -> void:
	_check(ToyProps.SCENES.size() == 5,
		"expected 5 toy scenes in ToyProps.SCENES, got %d" % ToyProps.SCENES.size())

	var dummy_city := CityWorld.new()
	dummy_city.bodies = Bodies.new()

	# ChemBody downward probe ray must collide with both terrain (1) and ToyProp (4).
	var chem_probe := ChemBody.new()
	root.add_child(chem_probe)
	var expected_mask := 1 | ToyProp.BODY_LAYER
	_check(chem_probe._ray.collision_mask == expected_mask,
		"ChemBody._ray.collision_mask expected %d (1 | ToyProp.BODY_LAYER), got %d" % [
			expected_mask, chem_probe._ray.collision_mask])
	chem_probe.free()
	for kind: StringName in ToyProps.SCENES.keys():
		var packed := ToyProps.SCENES[kind] as PackedScene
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
		toy.free()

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
