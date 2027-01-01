extends SceneTree
## Focused headless verification for worldwide multiplicative challenges:
##   1. All 24 SDF primitive families appear across POIs, SKYLINE tiles, and Open-Ocean tiles;
##      get_tile_sites(gx, gz) is deterministic across repeated calls.
##   2. Zero Mat.FOUNDATION voxels inside stamped obstacle bounds; sealed vaults
##      (GRAND_SEAM_VAULT, OPEN_HAZARD_DEN roof, DOUBLE_DECK_DROP, OCEAN_SEA_CAGE)
##      have zero walk-in openings > 0.50 m and use Mat.STEEL / Mat.RUSTED_STEEL outer shells.
##   3. Starter Pier (Bloody Burn) and closest Anchor Island (Intake + ANCHOR_TRIO) preserved.
##   4. Review Focus #1: SKYLINE tile eviction (> 170 m) & re-entry persistence for chests,
##      cleared hazards, and collapsible counts.
##   5. ChestLocator query (pickups.unopened_within) returns nearby SKYLINE and Open-Ocean chests.
##   6. Review Focus #4: 240-frame (4 s) live soak with zero player input on a populated city area
##      yields zero unexpected explosions or fires.
## Run with: godot --headless --path . --script res://tests/verify_worldwide_challenges.gd

const SEEDS: Array[int] = [1, 7, 42, 108, 999]
const SOAK_FRAMES := 240 ## 4 s at 60 Hz with zero player input
const CAPSULE_RADIUS := 0.25 ## 0.50 m walk-in diameter clearance probe

const ALL_24_FAMILIES: Array[StringName] = [
	&"GRAND_SEAM_VAULT",
	&"OPEN_HAZARD_DEN",
	&"CONCENTRIC_MONOLITH",
	&"BOOM_VEIN_MONOLITH",
	&"DOUBLE_DECK_DROP",
	&"ENCASED_TOY_CRUST",
	&"TALL_OVERHUNG_SPIRE",
	&"SLICK_COLLAR_TOWER",
	&"CANTILEVER_UNDERSIDE",
	&"STILT_PLATFORM",
	&"FELLING_MAST",
	&"HOLLOW_SILO",
	&"EXTERIOR_BUTTRESS",
	&"HARD_DISK_COLUMN",
	&"TUNNELABLE_WALL",
	&"CHECKERBOARD_LATTICE",
	&"VERTICAL_DIG_SHAFT",
	&"CUTAWAY_ANTFARM",
	&"SUNKEN_CAPPED_PIT",
	&"ANGLED_CHUTE",
	&"OCEAN_HIGHWAY_PYLON",
	&"OCEAN_SEA_CAGE",
	&"OCEAN_CRANE_GANTRY",
	&"OCEAN_SEA_STACK",
]

var _failures: Array[String] = []
var _checks := 0
var _started := false


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _run_all() -> void:
	_verify_seeds_primitives_and_vaults()
	await _verify_live_streaming_persistence_and_soak()

	if _failures.is_empty():
		print("ALL CHECKS PASSED (%d assertions across %d seeds + live streaming/soak)" % [_checks, SEEDS.size()])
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
		printerr("  [FAIL] " + msg)


static func _obs_to_world(origin: Vector3, yaw: float, l: Vector3) -> Vector3:
	var cy := cos(yaw)
	var sy := sin(yaw)
	return Vector3(origin.x + cy * l.x - sy * l.z, origin.y + l.y, origin.z + sy * l.x + cy * l.z)


static func _obs_yaw_from_chest(chest_yaw: float) -> float:
	# C++ obs_yaw_fwd(yaw) = (-sin(yaw), 0, cos(yaw)), chest_yaw = atan2(fwd.x, fwd.z) = -yaw.
	return -chest_yaw


static func _is_steel(mat: int) -> bool:
	return mat == Mat.STEEL or mat == Mat.RUSTED_STEEL


func _verify_seeds_primitives_and_vaults() -> void:
	var seen_families := {}
	var sealed_vault_counts := {
		&"GRAND_SEAM_VAULT": 0,
		&"OPEN_HAZARD_DEN": 0,
		&"DOUBLE_DECK_DROP": 0,
		&"OCEAN_SEA_CAGE": 0,
	}
	var foundation_hits := 0
	var foundation_samples := 0
	var sky_tiles_checked := 0
	var ocean_tiles_checked := 0

	for s in SEEDS:
		var g := CityTerrainGenerator.new()
		g.seed = s
		var pois: Array = g.get_pois()
		var spots: Array = g.get_chest_spots()
		var poi_sites: Dictionary = g.get_poi_sites()
		var poi_hazards: Array = poi_sites.get("hazards", [])
		var poi_toys: Array = poi_sites.get("toys", [])
		var poi_collapsibles: Array = poi_sites.get("collapsibles", [])

		# --- 3. Starter Pier (Bloody Burn) & Anchor Island (Intake + ANCHOR_TRIO) ---
		var loot_deal: Array[Dictionary] = Pickups.deal(g)
		var has_bloody_burn := false
		var has_intake := false
		var starter_pos := Vector3.ZERO
		for item in loot_deal:
			if item.get("value", &"") == &"bloody_burn":
				has_bloody_burn = true
				starter_pos = item.at
			elif item.get("value", &"") == &"intake":
				has_intake = true
		_check(has_bloody_burn, "seed %d: Starter Pier Bloody Burn chest missing" % s)
		_check(has_intake, "seed %d: guaranteed Intake chest missing" % s)

		var anchor_idx := _find_anchor_island(pois)
		_check(anchor_idx >= 0, "seed %d: closest Anchor Island missing" % s)
		if anchor_idx >= 0:
			var abox: AABB = (pois[anchor_idx] as Dictionary).aabb
			var anchor_has_intake := false
			for item in loot_deal:
				if item.get("value", &"") == &"intake" and abox.grow(2.0).has_point(item.at):
					anchor_has_intake = true
					break
			_check(anchor_has_intake, "seed %d: closest Anchor Island missing guaranteed Intake" % s)

			var toys := ToyProps.deal(g)
			var anchor_toys := {}
			for t in toys:
				if abox.has_point(t.at):
					anchor_toys[t.kind] = t.at
			for req: StringName in [&"brazier", &"rubber_pad", &"fuel_drum"]:
				_check(anchor_toys.has(req),
					"seed %d: Anchor Island missing ANCHOR_TRIO %s (got %s)" % [s, String(req), str(anchor_toys.keys())])

		if has_bloody_burn:
			_check(starter_pos.length() < 120.0, "seed %d: Starter Pier chest unexpectedly far (%s)" % [s, str(starter_pos)])

		# --- Classify POI primitives & check vaults + Mat.FOUNDATION ---
		var poi_obs_origins := _collect_obs_origins_from_sites(poi_hazards, poi_toys, poi_collapsibles)
		for chest_v in spots:
			var chest: Dictionary = chest_v
			var poi_idx := int(chest.get("poi_index", -1))
			if poi_idx < 0:
				continue
			var at: Vector3 = chest.at
			var yaw := _obs_yaw_from_chest(float(chest.get("yaw", 0.0)))
			var fam := _classify_non_ocean_by_chest(g, at, yaw, int(chest.get("lock_mode", 0)), poi_hazards, poi_toys, poi_collapsibles)
			if fam != &"":
				seen_families[fam] = true
				var origin := _origin_for_chest_family(fam, at, yaw)
				foundation_samples += 1
				if _has_foundation_in_obstacle(g, fam, origin, yaw):
					foundation_hits += 1
					_check(false, "seed %d: Mat.FOUNDATION found inside POI obstacle %s at %s" % [s, String(fam), str(origin)])
				if sealed_vault_counts.has(fam):
					sealed_vault_counts[fam] = int(sealed_vault_counts[fam]) + 1
					_verify_sealed_vault(g, s, fam, origin, yaw)

		for rec in poi_obs_origins:
			var kind_hint: StringName = rec.kind
			if kind_hint != &"":
				seen_families[kind_hint] = true
				var o: Vector3 = rec.origin
				foundation_samples += 1
				if g.is_solid(o) and g.get_material(o, 0.5) == Mat.FOUNDATION:
					foundation_hits += 1
					_check(false, "seed %d: Mat.FOUNDATION found inside POI site %s at %s" % [s, String(kind_hint), str(o)])
				if kind_hint == &"EXTERIOR_BUTTRESS":
					_verify_exterior_buttress_clearance(g, s, o, float(rec.get("yaw", 0.0)))

		# Direct check for ENCASED_TOY_CRUST via poi_toys slot == &"encased"
		for t_v in poi_toys:
			var t: Dictionary = t_v
			if t.get("slot", &"") == &"encased":
				seen_families[&"ENCASED_TOY_CRUST"] = true
				var tp: Vector3 = t.at
				foundation_samples += 1
				if g.is_solid(tp) and g.get_material(tp, 0.5) == Mat.FOUNDATION:
					foundation_hits += 1
					_check(false, "seed %d: Mat.FOUNDATION inside ENCASED_TOY_CRUST at %s" % [s, str(tp)])

		# --- Sample SKYLINE & Open-Ocean tiles for determinism, 24 families, vaults, Mat.FOUNDATION ---
		var det_checked := 0
		var pitch := g.get_tile_pitch()
		_check(pitch > 0.0, "seed %d: get_tile_pitch() must be > 0 (got %.2f)" % [s, pitch])
		for gx in range(-18, 19):
			for gz in range(-18, 19):
				# Skip very close tiles (no skyline/ocean) and sample broadly across inner skyline & outer ocean rings.
				var r_sq := gx * gx + gz * gz
				if r_sq < 9 or r_sq > 324:
					continue
				if (gx + gz) & 1 != 0 and r_sq < 120:
					continue
				var ts: Dictionary = g.get_tile_sites(gx, gz)
				if ts.is_empty():
					continue
				if det_checked < 6:
					var ts2: Dictionary = g.get_tile_sites(gx, gz)
					_check(ts == ts2, "seed %d: get_tile_sites(%d, %d) not deterministic across repeated calls" % [s, gx, gz])
					det_checked += 1

				var domain: StringName = ts.get("domain", &"")
				var t_chests: Array = ts.get("chests", [])
				var t_hazards: Array = ts.get("hazards", [])
				var t_toys: Array = ts.get("toys", [])
				var t_colls: Array = ts.get("collapsibles", [])

				if domain == &"skyline":
					sky_tiles_checked += 1
					for t_v in t_toys:
						var t: Dictionary = t_v
						if t.get("slot", &"") == &"encased":
							seen_families[&"ENCASED_TOY_CRUST"] = true
					for rec in _collect_obs_origins_from_sites(t_hazards, t_toys, t_colls):
						if rec.kind != &"":
							seen_families[rec.kind] = true
							if rec.kind == &"EXTERIOR_BUTTRESS":
								_verify_exterior_buttress_clearance(g, s, rec.origin, float(rec.get("yaw", 0.0)))
					for ch_v in t_chests:
						var ch: Dictionary = ch_v
						var at: Vector3 = ch.at
						var yaw := _obs_yaw_from_chest(float(ch.get("yaw", 0.0)))
						var fam := _classify_non_ocean_by_chest(g, at, yaw, int(ch.get("lock_mode", 0)), t_hazards, t_toys, t_colls)
						if fam != &"":
							seen_families[fam] = true
							var origin := _origin_for_chest_family(fam, at, yaw)
							foundation_samples += 1
							if _has_foundation_in_obstacle(g, fam, origin, yaw):
								foundation_hits += 1
								_check(false, "seed %d: Mat.FOUNDATION inside SKYLINE %s at %s" % [s, String(fam), str(origin)])
							if sealed_vault_counts.has(fam):
								sealed_vault_counts[fam] = int(sealed_vault_counts[fam]) + 1
								_verify_sealed_vault(g, s, fam, origin, yaw)
				elif domain == &"ocean":
					ocean_tiles_checked += 1
					var ofam := _classify_ocean_tile(g, t_chests, t_hazards, t_toys)
					if ofam != &"":
						seen_families[ofam] = true
						if ofam == &"OCEAN_SEA_CAGE" and not t_chests.is_empty():
							var ch: Dictionary = t_chests[0]
							var yaw := _obs_yaw_from_chest(float(ch.get("yaw", 0.0)))
							var origin := _obs_to_world(ch.at, yaw, Vector3(0.0, -3.02, 0.8))
							foundation_samples += 1
							if _has_foundation_in_obstacle(g, ofam, origin, yaw):
								foundation_hits += 1
								_check(false, "seed %d: Mat.FOUNDATION inside OCEAN_SEA_CAGE at %s" % [s, str(origin)])
							sealed_vault_counts[ofam] = int(sealed_vault_counts[ofam]) + 1
							_verify_sealed_vault(g, s, ofam, origin, yaw)
						elif not t_chests.is_empty():
							var cp: Vector3 = (t_chests[0] as Dictionary).at
							foundation_samples += 1
							if g.is_solid(cp + Vector3.DOWN * 0.4) and g.get_material(cp + Vector3.DOWN * 0.4, 0.5) == Mat.FOUNDATION:
								foundation_hits += 1
								_check(false, "seed %d: Mat.FOUNDATION under ocean landmark %s at %s" % [s, String(ofam), str(cp)])

	var missing: Array[StringName] = []
	for fam in ALL_24_FAMILIES:
		if not seen_families.has(fam):
			missing.append(fam)

	_check(sky_tiles_checked > 0, "Expected sampled SKYLINE tiles > 0")
	_check(ocean_tiles_checked > 0, "Expected sampled Open-Ocean tiles > 0")
	_check(missing.is_empty(),
		"Expected all 24 primitive families across sampled POIs/SKYLINE/Ocean; missing %d: %s" % [
			missing.size(), str(missing)])
	_check(foundation_hits == 0,
		"Expected zero Mat.FOUNDATION voxels inside stamped obstacle bounds (hits=%d / %d)" % [
			foundation_hits, foundation_samples])
	for vfam in sealed_vault_counts.keys():
		_check(int(sealed_vault_counts[vfam]) > 0,
			"Expected at least one %s sealed vault sampled for clearance verification" % String(vfam))

	print("Primitives summary: seen=%d/24 missing=%s sky_tiles=%d ocean_tiles=%d foundation_hits=%d/%d vaults=%s" % [
		seen_families.size(), str(missing), sky_tiles_checked, ocean_tiles_checked,
		foundation_hits, foundation_samples, str(sealed_vault_counts)])


func _verify_sealed_vault(g: CityTerrainGenerator, s: int, fam: StringName, origin: Vector3, yaw: float) -> void:
	match fam:
		&"GRAND_SEAM_VAULT":
			# Outer shell must be Mat.STEEL or Mat.RUSTED_STEEL.
			for lp: Vector3 in [
				Vector3(-3.7, 2.5, -3.2), Vector3(3.7, 2.5, -3.2),
				Vector3(-3.7, 2.5, 0.0), Vector3(3.7, 2.5, 0.0),
				Vector3(0.0, 5.1, 0.0),
			]:
				var wp := _obs_to_world(origin, yaw, lp)
				var m := g.get_material(wp, 0.5)
				_check(g.is_solid(wp) and _is_steel(m),
					"seed %d: GRAND_SEAM_VAULT shell at local %s must be steel/rusted_steel (solid=%s mat=%d)" % [
						s, str(lp), str(g.is_solid(wp)), m])
			# Both 0.40 m vertical peek-slots (x = -2.5 and +2.5, z in [2.7, 3.7]) must block 0.50 m capsule.
			for sx: float in [-2.5, 2.5]:
				for sy: float in [1.4, 2.2, 3.0]:
					var slot_wp := _obs_to_world(origin, yaw, Vector3(sx, sy, 3.2))
					_check(not _capsule_passes_z(g, origin, yaw, sx, sy, 3.2),
						"seed %d: GRAND_SEAM_VAULT peek-slot at x=%.1f y=%.1f (%s) allows > 0.50 m capsule!" % [
							s, sx, sy, str(slot_wp)])
		&"OPEN_HAZARD_DEN":
			for lp: Vector3 in [
				Vector3(-2.75, 2.0, -2.75), Vector3(2.75, 2.0, -2.75),
				Vector3(0.0, 4.5, -2.0), Vector3(0.0, 4.5, 2.0),
			]:
				var wp := _obs_to_world(origin, yaw, lp)
				var m := g.get_material(wp, 0.5)
				_check(g.is_solid(wp) and _is_steel(m),
					"seed %d: OPEN_HAZARD_DEN shell at local %s must be steel/rusted_steel (solid=%s mat=%d)" % [
						s, str(lp), str(g.is_solid(wp)), m])
			# Both 0.40 x 0.40 m roof eye-sockets (x = -1.0 and +1.0, z = 0.0, y in [4.0, 5.0]) must block 0.50 m capsule.
			for sx: float in [-1.0, 1.0]:
				_check(not _capsule_passes_y(g, origin, yaw, sx, 4.5, 0.0),
					"seed %d: OPEN_HAZARD_DEN roof eye-socket at x=%.1f allows > 0.50 m capsule!" % [s, sx])
		&"DOUBLE_DECK_DROP":
			for lp: Vector3 in [
				Vector3(-3.0, 3.0, -3.0), Vector3(3.0, 3.0, -3.0),
				Vector3(0.0, 7.1, 0.0), Vector3(-2.0, 1.9, 3.0), Vector3(2.0, 1.9, 3.0),
			]:
				var wp := _obs_to_world(origin, yaw, lp)
				var m := g.get_material(wp, 0.5)
				_check(g.is_solid(wp) and _is_steel(m),
					"seed %d: DOUBLE_DECK_DROP shell at local %s must be steel/rusted_steel (solid=%s mat=%d)" % [
						s, str(lp), str(g.is_solid(wp)), m])
			# Lower 0.40 m peek-slit (x = 0.0, y = 1.9, z in [2.5, 3.5]) must block 0.50 m capsule.
			_check(not _capsule_passes_z(g, origin, yaw, 0.0, 1.9, 3.0),
				"seed %d: DOUBLE_DECK_DROP lower peek-slit allows > 0.50 m capsule!" % s)
		&"OCEAN_SEA_CAGE":
			for lp: Vector3 in [
				Vector3(-2.7, 5.4, -2.7), Vector3(2.7, 5.4, -2.7),
				Vector3(0.0, 8.3, 0.0), Vector3(0.0, 5.4, -2.7),
			]:
				var wp := _obs_to_world(origin, yaw, lp)
				var m := g.get_material(wp, 0.5)
				_check(g.is_solid(wp) and _is_steel(m),
					"seed %d: OCEAN_SEA_CAGE shell at local %s must be steel/rusted_steel (solid=%s mat=%d)" % [
						s, str(lp), str(g.is_solid(wp)), m])
			# All three 0.40 m vertical cage slots (x = -1.6, 0.0, +1.6, z in [2.2, 3.2]) must block 0.50 m capsule.
			for sx: float in [-1.6, 0.0, 1.6]:
				for sy: float in [4.2, 5.4, 6.6]:
					_check(not _capsule_passes_z(g, origin, yaw, sx, sy, 2.7),
						"seed %d: OCEAN_SEA_CAGE cage bar gap at x=%.1f y=%.1f allows > 0.50 m capsule!" % [s, sx, sy])


func _capsule_passes_z(g: CityTerrainGenerator, origin: Vector3, yaw: float, lx: float, ly: float, lz: float) -> bool:
	# A 0.50 m diameter horizontal capsule (radius 0.25 m) passes only if no solid voxel touches its rim.
	for dx: float in [-CAPSULE_RADIUS, 0.0, CAPSULE_RADIUS]:
		for dy: float in [-CAPSULE_RADIUS, 0.0, CAPSULE_RADIUS]:
			var wp := _obs_to_world(origin, yaw, Vector3(lx + dx, ly + dy, lz))
			if g.is_solid(wp):
				return false
	return true


func _capsule_passes_y(g: CityTerrainGenerator, origin: Vector3, yaw: float, lx: float, ly: float, lz: float) -> bool:
	for dx: float in [-CAPSULE_RADIUS, 0.0, CAPSULE_RADIUS]:
		for dz: float in [-CAPSULE_RADIUS, 0.0, CAPSULE_RADIUS]:
			var wp := _obs_to_world(origin, yaw, Vector3(lx + dx, ly, lz + dz))
			if g.is_solid(wp):
				return false
	return true


func _verify_exterior_buttress_clearance(g: CityTerrainGenerator, s: int, bridge_at: Vector3, yaw: float) -> void:
	# Underneath bridge_gap (BrittleSlabHazard probe depth -0.32 m and drop zone) must be open air.
	for lx: float in [-0.8, 0.0, 0.8]:
		for lz: float in [-0.8, 0.0, 0.8]:
			var under_wp := _obs_to_world(bridge_at, yaw, Vector3(lx, -0.45, lz))
			_check(not g.is_solid(under_wp),
				"seed %d: EXTERIOR_BUTTRESS bridge_gap must have open air beneath local (%.1f, -0.45, %.1f) at %s" % [
					s, lx, lz, str(under_wp)])
	# BalanceBeamHazard plank span (x in [-3.25, 3.25], y = +1.35) must clear the buttress braces.
	for lx: float in [-3.1, -1.3, 0.0, 1.3, 3.1]:
		var beam_wp := _obs_to_world(bridge_at, yaw, Vector3(lx, 1.35, 0.0))
		_check(not g.is_solid(beam_wp),
			"seed %d: EXTERIOR_BUTTRESS braces must clear BalanceBeam plank at local (%.1f, 1.35, 0.0) %s" % [
				s, lx, str(beam_wp)])


func _collect_obs_origins_from_sites(hazards: Array, _toys: Array, colls: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h_v in hazards:
		var h: Dictionary = h_v
		var slot: StringName = h.get("slot", &"")
		if slot == &"pit_cap":
			out.append({"kind": &"SUNKEN_CAPPED_PIT", "origin": h.at, "yaw": float(h.get("yaw", 0.0))})
		elif slot == &"bridge_gap":
			out.append({"kind": &"EXTERIOR_BUTTRESS", "origin": h.at, "yaw": float(h.get("yaw", 0.0))})
	for c_v in colls:
		var c: Dictionary = c_v
		var sup: AABB = c.get("support_aabb", AABB())
		var up: AABB = c.get("upper_aabb", AABB())
		var sw := maxf(sup.size.x, sup.size.z)
		var uh := up.size.y
		if sw >= 4.0 and uh <= 2.2:
			out.append({"kind": &"STILT_PLATFORM", "origin": sup.get_center()})
		elif uh > 6.5:
			out.append({"kind": &"FELLING_MAST", "origin": sup.get_center()})
		else:
			out.append({"kind": &"HARD_DISK_COLUMN", "origin": sup.get_center()})
	return out


func _origin_for_chest_family(fam: StringName, at: Vector3, yaw: float) -> Vector3:
	match fam:
		&"GRAND_SEAM_VAULT":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 1.6))
		&"OPEN_HAZARD_DEN":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 1.35))
		&"DOUBLE_DECK_DROP":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.8))
		&"BOOM_VEIN_MONOLITH":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.0))
		&"HOLLOW_SILO":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.6))
		&"CHECKERBOARD_LATTICE":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.8))
		&"CONCENTRIC_MONOLITH":
			return _obs_to_world(at, yaw, Vector3(0.0, -0.1, 0.0))
		&"OCEAN_SEA_CAGE":
			return _obs_to_world(at, yaw, Vector3(0.0, -3.02, 0.8))
		_:
			return at


func _has_foundation_in_obstacle(g: CityTerrainGenerator, fam: StringName, origin: Vector3, yaw: float) -> bool:
	var probes: Array[Vector3] = [
		Vector3(0.0, 0.2, 0.0),
		Vector3(-2.0, 1.5, 0.0), Vector3(2.0, 1.5, 0.0),
		Vector3(0.0, 1.5, -2.0), Vector3(0.0, 1.5, 2.0),
		Vector3(0.0, 4.5, 0.0),
	]
	if fam == &"OCEAN_SEA_CAGE":
		probes = [Vector3(0.0, 2.5, 0.0), Vector3(-2.7, 5.4, -2.7), Vector3(2.7, 5.4, 2.7), Vector3(0.0, 8.3, 0.0)]
	for lp in probes:
		var wp := _obs_to_world(origin, yaw, lp)
		if g.is_solid(wp) and g.get_material(wp, 0.5) == Mat.FOUNDATION:
			return true
	return false


func _classify_non_ocean_by_chest(g: CityTerrainGenerator, at: Vector3, yaw: float, lock_mode: int,
		hazards: Array, toys: Array, _colls: Array) -> StringName:
	if lock_mode == 2:
		var p_ice := at + Vector3.UP * 4.5
		var p_glass := at + Vector3.UP * 3.25
		var p_con := at + Vector3.UP * 1.2
		if g.get_material(p_ice, 0.5) == Mat.ICE and g.get_material(p_glass, 0.5) == Mat.GLASS and g.get_material(p_con, 0.5) == Mat.CONCRETE:
			return &"CONCENTRIC_MONOLITH"

	# Check exact vault/room footprints relative to chest local coordinates.
	# GRAND_SEAM_VAULT: chest at (0, 0.42, -1.6)
	var gv_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 1.6))
	if _is_steel(g.get_material(_obs_to_world(gv_o, yaw, Vector3(0.0, 5.1, 0.0)), 0.5)) \
			and g.is_solid(_obs_to_world(gv_o, yaw, Vector3(-3.7, 2.5, 0.0))) \
			and g.is_solid(_obs_to_world(gv_o, yaw, Vector3(3.7, 2.5, 0.0))) \
			and not g.is_solid(_obs_to_world(gv_o, yaw, Vector3(-2.5, 2.2, 3.2))) \
			and not g.is_solid(_obs_to_world(gv_o, yaw, Vector3(2.5, 2.2, 3.2))) \
			and g.is_solid(_obs_to_world(gv_o, yaw, Vector3(0.0, 1.9, 3.2))):
		return &"GRAND_SEAM_VAULT"

	# OPEN_HAZARD_DEN: chest at (0, 0.42, -1.35), roof at y=4.5 with two eye-sockets at x=±1, z=0
	var od_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 1.35))
	if _is_steel(g.get_material(_obs_to_world(od_o, yaw, Vector3(0.0, 4.5, 0.0)), 0.5)) \
			and not g.is_solid(_obs_to_world(od_o, yaw, Vector3(-1.0, 4.5, 0.0))) \
			and not g.is_solid(_obs_to_world(od_o, yaw, Vector3(1.0, 4.5, 0.0))) \
			and not g.is_solid(_obs_to_world(od_o, yaw, Vector3(0.0, 1.8, 2.75))) \
			and g.is_solid(_obs_to_world(od_o, yaw, Vector3(0.0, 3.6, 2.75))):
		return &"OPEN_HAZARD_DEN"

	# DOUBLE_DECK_DROP: chest at (0, 0.42, -0.8), roof at y=7.1, lower slit at (0, 1.9, 3.0), upper door open at (0, 5.0, 3.0)
	var dd_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.8))
	if _is_steel(g.get_material(_obs_to_world(dd_o, yaw, Vector3(0.0, 7.1, 0.0)), 0.5)) \
			and not g.is_solid(_obs_to_world(dd_o, yaw, Vector3(0.0, 1.9, 3.0))) \
			and g.is_solid(_obs_to_world(dd_o, yaw, Vector3(-1.2, 1.9, 3.0))) \
			and not g.is_solid(_obs_to_world(dd_o, yaw, Vector3(0.0, 5.0, 3.0))) \
			and g.is_solid(_obs_to_world(dd_o, yaw, Vector3(0.0, 3.5, 0.0))):
		return &"DOUBLE_DECK_DROP"

	# BOOM_VEIN_MONOLITH: chest at (0, 0.42, 0), front fuel + rubble vein at z=2.3
	var bv_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.0))
	if g.get_material(_obs_to_world(bv_o, yaw, Vector3(0.0, 1.05, 2.3)), 0.5) == Mat.FUEL \
			and g.get_material(_obs_to_world(bv_o, yaw, Vector3(0.0, 2.25, 2.3)), 0.5) == Mat.RUBBLE:
		return &"BOOM_VEIN_MONOLITH"

	# CHECKERBOARD_LATTICE: chest at (0, 0.42, -0.8), front 3x3 steel grid at z=2.0
	var cl_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.8))
	if g.get_material(_obs_to_world(cl_o, yaw, Vector3(-1.0, 2.0, 2.0)), 0.5) == Mat.STEEL \
			and g.get_material(_obs_to_world(cl_o, yaw, Vector3(1.0, 2.0, 2.0)), 0.5) == Mat.STEEL \
			and g.get_material(_obs_to_world(cl_o, yaw, Vector3(0.0, 2.0, 2.0)), 0.5) == Mat.STEEL \
			and _is_steel(g.get_material(_obs_to_world(cl_o, yaw, Vector3(0.0, 5.2, 0.0)), 0.5)):
		return &"CHECKERBOARD_LATTICE"

	# CUTAWAY_ANTFARM: chest at (1.1, 9.57, 0.05), full glass front wall
	var af_o := _obs_to_world(at, yaw, Vector3(-1.1, -9.57, -0.05))
	if g.get_material(_obs_to_world(af_o, yaw, Vector3(0.0, 5.0, 1.0)), 0.5) == Mat.GLASS \
			and g.get_material(_obs_to_world(af_o, yaw, Vector3(0.0, 10.65, 0.0)), 0.5) == Mat.RUSTED_STEEL:
		return &"CUTAWAY_ANTFARM"

	# VERTICAL_DIG_SHAFT: chest at (0, 0.42, 0) inside rusted steel shaft with layered plug at y=5.3/6.7
	var vd_o := at - Vector3.UP * 0.42
	if g.get_material(_obs_to_world(vd_o, yaw, Vector3(-2.0, 4.0, 0.0)), 0.5) == Mat.RUSTED_STEEL \
			and g.get_material(_obs_to_world(vd_o, yaw, Vector3(2.0, 4.0, 0.0)), 0.5) == Mat.RUSTED_STEEL \
			and g.is_solid(_obs_to_world(vd_o, yaw, Vector3(0.0, 5.3, 0.0))) \
			and g.is_solid(_obs_to_world(vd_o, yaw, Vector3(0.0, 6.7, 0.0))):
		return &"VERTICAL_DIG_SHAFT"

	# ANGLED_CHUTE: chest at (0, 0.42, 2.35), sloped steel ramp behind + toy elevated ~3.83 m
	var ac_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, -2.35))
	var plug_mat := g.get_material(_obs_to_world(ac_o, yaw, Vector3(0.0, 1.2, 1.5)), 0.5)
	if (plug_mat == Mat.ICE or plug_mat == Mat.FUEL) \
			and g.get_material(_obs_to_world(ac_o, yaw, Vector3(0.0, 2.2, -2.4)), 0.5) == Mat.RUSTED_STEEL:
		return &"ANGLED_CHUTE"

	# TUNNELABLE_WALL: chest at (0, 0.42, -1.6), floor hazard at (0, 0.02, 2.8)
	var tw_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 1.6))
	var tw_fill := g.get_material(_obs_to_world(tw_o, yaw, Vector3(0.0, 2.0, 0.6)), 0.5)
	if (tw_fill == Mat.SAND or tw_fill == Mat.RUBBLE) \
			and _is_steel(g.get_material(_obs_to_world(tw_o, yaw, Vector3(-3.0, 2.5, 0.0)), 0.5)) \
			and _is_steel(g.get_material(_obs_to_world(tw_o, yaw, Vector3(3.0, 2.5, 0.0)), 0.5)):
		return &"TUNNELABLE_WALL"

	# HOLLOW_SILO: chest at (0, 0.42, -0.6), wall hazard ~6 m higher, open roof vent above
	var hs_o := _obs_to_world(at, yaw, Vector3(0.0, -0.42, 0.6))
	for h_v in hazards:
		var h: Dictionary = h_v
		if h.get("slot", &"") == &"wall":
			var hp: Vector3 = h.at
			var d_xz := Vector2(hp.x - hs_o.x, hp.z - hs_o.z).length()
			if d_xz > 2.2 and d_xz < 3.4 and hp.y > hs_o.y + 4.5:
				return &"HOLLOW_SILO"

	# CANTILEVER_UNDERSIDE: overhang hazard ~1.5 m below chest & toy ~4.0 m below chest
	var has_near_overhang := false
	var has_cant_toy := false
	for h_v in hazards:
		var h: Dictionary = h_v
		if h.get("slot", &"") == &"overhang":
			var hp: Vector3 = h.at
			if absf(hp.y - (at.y - 1.47)) < 0.35 and Vector2(hp.x - at.x, hp.z - at.z).length() < 3.0:
				has_near_overhang = true
	for t_v in toys:
		var t: Dictionary = t_v
		var tp: Vector3 = t.at
		if absf(tp.y - (at.y - 4.0)) < 0.4 and Vector2(tp.x - at.x, tp.z - at.z).length() < 1.5:
			has_cant_toy = true
	if has_near_overhang and has_cant_toy:
		return &"CANTILEVER_UNDERSIDE"

	# TALL_OVERHUNG_SPIRE: overhang hazard ~1.27 m below chest, offset ~2.1 m horizontally
	for h_v in hazards:
		var h: Dictionary = h_v
		if h.get("slot", &"") == &"overhang":
			var hp: Vector3 = h.at
			if absf(hp.y - (at.y - 1.27)) < 0.35 and Vector2(hp.x - at.x, hp.z - at.z).length() > 1.5 \
					and Vector2(hp.x - at.x, hp.z - at.z).length() < 2.6:
				return &"TALL_OVERHUNG_SPIRE"

	# SLICK_COLLAR_TOWER: wall hazard ~8-12 m below chest, ice/glass collar mid-height
	for h_v in hazards:
		var h: Dictionary = h_v
		if h.get("slot", &"") == &"wall":
			var hp: Vector3 = h.at
			var d_xz := Vector2(hp.x - at.x, hp.z - at.z).length()
			if d_xz > 1.0 and d_xz < 1.8 and at.y - hp.y >= 7.5:
				return &"SLICK_COLLAR_TOWER"

	return &""


func _classify_ocean_tile(_g: CityTerrainGenerator, chests: Array, hazards: Array, _toys: Array) -> StringName:
	if chests.is_empty():
		return &""
	var has_wall := false
	var has_overhang := false
	var has_deck := false
	var deck_y := -999.0
	for h_v in hazards:
		var h: Dictionary = h_v
		var slot: StringName = h.get("slot", &"")
		if slot == &"wall":
			has_wall = true
		elif slot == &"overhang":
			has_overhang = true
		elif slot == &"ocean_deck":
			has_deck = true
			deck_y = (h.at as Vector3).y
	var ch_y := ((chests[0] as Dictionary).at as Vector3).y
	if has_wall and has_deck:
		return &"OCEAN_SEA_STACK"
	if has_deck and not has_overhang and deck_y > ch_y + 4.0:
		return &"OCEAN_SEA_CAGE"
	if has_overhang and has_deck:
		if ch_y >= 12.9 and deck_y < 4.5:
			return &"OCEAN_CRANE_GANTRY"
		return &"OCEAN_HIGHWAY_PYLON"
	return &""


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


func _find_test_tiles(g: CityTerrainGenerator) -> Dictionary:
	var sky_tile := Vector2i(9999, 9999)
	var sky_chest := Vector3.ZERO
	var sky_haz_pos := Vector3.ZERO
	var ocean_tile := Vector2i(9999, 9999)
	var ocean_chest := Vector3.ZERO

	for gx in range(-22, 23):
		for gz in range(-22, 23):
			var r_sq := gx * gx + gz * gz
			if r_sq < 12:
				continue
			var ts: Dictionary = g.get_tile_sites(gx, gz)
			if ts.is_empty():
				continue
			var domain: StringName = ts.get("domain", &"")
			var chests: Array = ts.get("chests", [])
			var hazards: Array = ts.get("hazards", [])
			if sky_tile.x == 9999 and domain == &"skyline" and not chests.is_empty() and not hazards.is_empty():
				sky_tile = Vector2i(gx, gz)
				sky_chest = (chests[0] as Dictionary).at
				sky_haz_pos = (hazards[0] as Dictionary).at
			elif ocean_tile.x == 9999 and domain == &"ocean" and not chests.is_empty():
				ocean_tile = Vector2i(gx, gz)
				ocean_chest = (chests[0] as Dictionary).at
			if sky_tile.x != 9999 and ocean_tile.x != 9999:
				break
		if sky_tile.x != 9999 and ocean_tile.x != 9999:
			break
	return {
		"sky_tile": sky_tile,
		"sky_chest": sky_chest,
		"sky_haz_pos": sky_haz_pos,
		"ocean_tile": ocean_tile,
		"ocean_chest": ocean_chest,
	}


func _verify_live_streaming_persistence_and_soak() -> void:
	var city_scene := load("res://game/world/city_world.tscn") as PackedScene
	var player_scene := load("res://game/player/player.tscn") as PackedScene
	_check(city_scene != null and player_scene != null, "Failed to load city_world.tscn or player.tscn")
	if city_scene == null or player_scene == null:
		return

	var city := city_scene.instantiate() as CityWorld
	city.run_seed = 42
	root.add_child(city)

	_check(city.toy_props._poi_toy_entries.size() > 0,
		"Expected named POI toy_sites spawned in city.toy_props._poi_toy_entries (got %d)" % city.toy_props._poi_toy_entries.size())

	var exploded_count := [0]
	city.world.exploded.connect(func(_c: Vector3, _r: float, _res: Dictionary) -> void:
		exploded_count[0] = int(exploded_count[0]) + 1)

	var targets := _find_test_tiles(city.generator)
	var sky_tile: Vector2i = targets.sky_tile
	var sky_chest: Vector3 = targets.sky_chest
	var sky_haz_pos: Vector3 = targets.sky_haz_pos
	var ocean_tile: Vector2i = targets.ocean_tile
	var ocean_chest: Vector3 = targets.ocean_chest
	_check(sky_tile.x != 9999, "Could not find a SKYLINE tile with both chest & hazard for persistence test")
	_check(ocean_tile.x != 9999, "Could not find an Open-Ocean tile with chest for ChestLocator test")

	var player := player_scene.instantiate() as Player
	player.is_local = false
	player.city = city
	player.position = sky_chest + Vector3(0.0, 2.0, 0.0)
	var viewer := VoxelViewer.new()
	viewer.view_distance = 72.0
	player.add_child(viewer)
	root.add_child(player)
	player.active = false

	# --- 4. Review Focus #1: SKYLINE tile eviction (> 170 m) & re-entry persistence ---
	if sky_tile.x != 9999:
		var live_chest: Pickup = null
		var live_haz: Node = null
		var chest_sid: StringName = &""
		var haz_sid: StringName = &""
		var chest_ok := false
		var haz_ok := false

		for _f in 420:
			await physics_frame
			city.world_hazards._process(0.6)
			city.pickups._process(0.6)
			if not city.world_hazards.is_tile_loaded(sky_tile):
				continue
			for sid_v in city.pickups._tile_live:
				var pk := city.pickups._tile_live[sid_v] as Pickup
				if pk != null and is_instance_valid(pk) and pk.global_position.distance_to(sky_chest) < 3.0:
					live_chest = pk
					chest_sid = sid_v
					chest_ok = true
					break
			var tdata: Dictionary = city.world_hazards._loaded_tiles.get(sky_tile, {})
			for entry_v in tdata.get("entries", []):
				var entry: Dictionary = entry_v
				var lv: Variant = entry.get("live")
				if lv != null and is_instance_valid(lv):
					live_haz = lv as Node
					haz_sid = entry.id
					haz_ok = true
					break
			if chest_ok and haz_ok:
				break

		_check(chest_ok, "SKYLINE tile %s chest failed to stream live near %s" % [str(sky_tile), str(sky_chest)])
		_check(haz_ok, "SKYLINE tile %s hazard failed to stream live near %s" % [str(sky_tile), str(sky_haz_pos)])

		# --- 5. ChestLocator query returns nearby SKYLINE chest before opening ---
		var nearby_sky := city.pickups.unopened_within(sky_chest, 12.0)
		var found_sky_in_locator := false
		for entry in nearby_sky:
			if entry.get("site_id", &"") == chest_sid:
				found_sky_in_locator = true
				break
		_check(found_sky_in_locator, "pickups.unopened_within() must return nearby unopened SKYLINE chest %s" % String(chest_sid))

		if chest_ok:
			live_chest._open_chest()
			_check(live_chest.state != Pickup.State.CLOSED and city.pickups._opened_ids.has(chest_sid),
				"Opening SKYLINE chest must persist its site_id in pickups._opened_ids")

		if haz_ok:
			if live_haz is WorldHazard:
				(live_haz as WorldHazard).mark_cleared()
			elif live_haz is ToyProp:
				(live_haz as ToyProp)._deplete()
			_check(city.world_hazards._cleared_ids.has(haz_sid),
				"Clearing SKYLINE hazard/toy %s must persist its site_id in world_hazards._cleared_ids" % String(haz_sid))

		var colls_before := _count_loaded_collapsibles(city.world_hazards)

		# Move player > 170 m away (240 m) until the SKYLINE tile evicts.
		var pitch := city.generator.get_tile_pitch()
		var sky_ctr := Vector3((float(sky_tile.x) + 0.5) * pitch, 20.0, (float(sky_tile.y) + 0.5) * pitch)
		player.global_position = sky_ctr + Vector3(240.0, 0.0, 0.0)
		var evicted := false
		for _f in 12:
			await physics_frame
			city.world_hazards._process(0.6)
			city.pickups._process(0.6)
			if not city.world_hazards.is_tile_loaded(sky_tile) and not city.pickups._loaded_tiles.has(sky_tile):
				evicted = true
				break
		_check(evicted, "SKYLINE tile %s must evict when player moves 240 m (> 170 m) away" % str(sky_tile))

		# Return to the SKYLINE tile and assert neither chest nor cleared hazard respawns,
		# and collapsible count does not grow.
		player.global_position = sky_chest + Vector3(0.0, 2.0, 0.0)
		for _f in 30:
			await physics_frame
			city.world_hazards._process(0.6)
			city.pickups._process(0.6)
			if city.world_hazards.is_tile_loaded(sky_tile):
				break

		_check(not city.pickups._tile_entries.has(chest_sid) and not city.pickups._tile_live.has(chest_sid),
			"Opened SKYLINE chest %s must NOT respawn on tile re-entry" % String(chest_sid))
		var sky_re_data: Dictionary = city.world_hazards._loaded_tiles.get(sky_tile, {})
		var haz_respawned := false
		for entry_v in sky_re_data.get("entries", []):
			if (entry_v as Dictionary).id == haz_sid:
				haz_respawned = true
				break
		_check(not haz_respawned,
			"Cleared SKYLINE hazard %s must NOT respawn on tile re-entry" % String(haz_sid))
		var colls_after := _count_loaded_collapsibles(city.world_hazards)
		_check(colls_after <= colls_before,
			"Collapsible count must not grow on SKYLINE tile eviction & re-entry (before=%d after=%d)" % [
				colls_before, colls_after])

	# --- 5. ChestLocator query returns nearby Open-Ocean chest ---
	if ocean_tile.x != 9999:
		player.global_position = ocean_chest + Vector3(0.0, 2.0, 0.0)
		for _f in 20:
			await physics_frame
			city.pickups._process(0.6)
			if city.pickups._loaded_tiles.has(ocean_tile):
				break
		var nearby_ocean := city.pickups.unopened_within(ocean_chest, 12.0)
		var found_ocean := false
		for entry in nearby_ocean:
			var pos: Vector3 = entry.at
			if pos.distance_to(ocean_chest) < 1.5:
				found_ocean = true
				break
		_check(found_ocean, "pickups.unopened_within() must return nearby Open-Ocean chest at %s" % str(ocean_chest))

	# --- 6. Review Focus #4: 240-frame (4 s) live soak with zero player input ---
	var anchor_idx := _find_anchor_island(city.generator.get_pois())
	_check(anchor_idx >= 0, "seed 42 missing Anchor Island for live soak")
	if anchor_idx >= 0:
		var anchor_aabb: AABB = (city.generator.get_pois()[anchor_idx] as Dictionary).aabb
		var anchor_ctr := anchor_aabb.get_center()
		player.global_position = anchor_ctr + Vector3(0.0, 4.0, 0.0)
		exploded_count[0] = 0
		for _f in 120:
			await physics_frame
			city.world_hazards._process(0.6)
			city.landmarks._process(0.6)
			city.toy_props._process(0.6)
		# Run full 240-frame (4 s) zero-input soak.
		for _f in SOAK_FRAMES:
			await physics_frame
		var burning := city.world.get_burning_points(anchor_aabb.grow(10.0), 16)
		_check(int(exploded_count[0]) == 0,
			"240-frame live soak suffered %d unexpected explosion(s)" % int(exploded_count[0]))
		_check(burning.is_empty(),
			"240-frame live soak suffered %d unexpected burning voxel(s), first=%s" % [
				burning.size(), str(burning[0]) if not burning.is_empty() else ""])

	# --- 7. Verify ToyProps._evict_tile() does NOT free a currently held ToyProp ---
	var held_tile := Vector2i(999, 999)
	var held_sid := &"test_held_toy_evict"
	var held_toy := (load("res://game/world/toys/rubber_bumper_toy.tscn") as PackedScene).instantiate() as ToyProp
	held_toy.position = player.global_position + Vector3(0.0, 1.0, 0.0)
	held_toy.setup(city, Vector3.FORWARD, false)
	city.toy_props.add_child(held_toy)
	held_toy.begin_hold(player)
	city.toy_props._tile_entries[held_sid] = {
		"id": held_sid,
		"kind": &"rubber_pad",
		"at": held_toy.global_position,
		"approach": Vector3.FORWARD,
		"slot": &"open",
		"tile": held_tile,
		"proxy": null,
		"live": held_toy,
	}
	city.toy_props._loaded_tiles[held_tile] = [held_sid]
	city.toy_props._evict_tile(held_tile)
	_check(is_instance_valid(held_toy) and not held_toy.is_queued_for_deletion() and held_toy.is_held(),
		"ToyProps._evict_tile() must NOT free a currently held ToyProp")
	_check(city.toy_props._depleted_ids.has(held_sid),
		"Preserved held ToyProp site_id must be marked in _depleted_ids to avoid respawning")
	if is_instance_valid(held_toy):
		held_toy.end_hold(Vector3.ZERO)
		held_toy.free()

	player.free()
	city.free()


func _count_loaded_collapsibles(wh: WorldHazards) -> int:
	var seen := {}
	for tdata_v in wh._loaded_tiles.values():
		for cid_v in (tdata_v as Dictionary).get("collapsibles", []):
			seen[cid_v] = true
	return seen.size()
