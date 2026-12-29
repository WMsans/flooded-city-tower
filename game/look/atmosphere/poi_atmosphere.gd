class_name PoiAtmosphere
extends Node3D
## Batched natural atmospheric notation for all 6 major archipelago POIs:
##   1. Soot smoke pool (smoke_puff_a + cloud_noise_b): Freighter boiler plumes + sunken island embers.
##   2. Pale mist / cloud halo pool (mist_puff_a + cloud_noise_a): Seawall cryo cascade, floating island halos,
##      sunken island surf mist, and skyline ruin-cluster canyon mist.
##   3. Storm collar pool (smoke_puff_b + cloud_noise_a) + periodic crown arcs: Beacon Spire storm crown.
##
## Spawned directly from city.generator.get_pois() and city.landmarks.plan (independent of 40 m chunk load).

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const TEX_SMOKE_A := preload("res://game/look/atmosphere/textures/smoke_puff_a.png")
const TEX_SMOKE_B := preload("res://game/look/atmosphere/textures/smoke_puff_b.png")
const TEX_MIST_A := preload("res://game/look/atmosphere/textures/mist_puff_a.png")
const TEX_NOISE_A := preload("res://game/look/atmosphere/textures/cloud_noise_a.png")
const TEX_NOISE_B := preload("res://game/look/atmosphere/textures/cloud_noise_b.png")

const FLOOD_CHECK_INTERVAL := 0.5

# Puff counts per anchor
const BOILER_PUFFS := 14
const EMBERS_PUFFS := 7
const CRYO_PUFFS := 18
const FLOATING_PUFFS := 12
const SURF_PUFFS := 6
const RUIN_PUFFS := 8
const SPIRE_PUFFS := 16

# Archetype visibility ranges (meters)
const BOILER_RANGE := 700.0
const EMBERS_RANGE := 450.0
const CRYO_RANGE := 620.0
const FLOATING_RANGE := 800.0
const SURF_RANGE := 450.0
const RUIN_RANGE := 580.0
const SPIRE_RANGE := 900.0

# Beacon Spire crown arc timing & radius
const ARC_INTERVAL_MIN := 2.5
const ARC_INTERVAL_MAX := 5.0
const ARC_RADIUS_MIN := 14.0
const ARC_RADIUS_MAX := 22.0

# Anchor kinds inside each pool
enum SmokeKind { BOILER, EMBERS }
enum MistKind { CRYO, FLOATING, SURF, RUIN }

var _rng := RandomNumberGenerator.new()
var _laid := false
var _time := 0.0
var _last_usec := 0
var _flood_clock := 0.0
var _arc_timer := 3.0

var _smoke_node: MultiMeshInstance3D
var _smoke_mm: MultiMesh
var _smoke_mat: ShaderMaterial
var _smoke_anchors: Array[Dictionary] = []

var _mist_node: MultiMeshInstance3D
var _mist_mm: MultiMesh
var _mist_mat: ShaderMaterial
var _mist_anchors: Array[Dictionary] = []

var _storm_node: MultiMeshInstance3D
var _storm_mm: MultiMesh
var _storm_mat: ShaderMaterial
var _storm_anchors: Array[Dictionary] = []

var _arc_root: Node3D


## Reads `city.generator.get_pois()` and `city.landmarks.plan` and builds the 3 batched MultiMesh pools.
## Skips cleanly when running headless, without a city, or in `flat_room` debug mode.
func lay(city: CityWorld) -> void:
	clear()
	if DisplayServer.get_name() == "headless":
		return
	if city == null or city.flat_room:
		return
	if city.generator == null or city.landmarks == null:
		return

	_rng.seed = int(city.run_seed) ^ 0x504F4941
	_last_usec = Time.get_ticks_usec()
	_arc_timer = _rng.randf_range(ARC_INTERVAL_MIN, ARC_INTERVAL_MAX)

	var smoke_count := 0
	var mist_count := 0
	var storm_count := 0

	var flood_y := city.flood.level if city.flood != null else 0.0

	# Landmark-tied signatures from landmarks.plan (independent of chunk streaming).
	for entry_v in city.landmarks.plan:
		var entry: Dictionary = entry_v
		var kind: StringName = entry.get("kind", &"")
		var at: Vector3 = entry.get("at", Vector3.ZERO)
		match kind:
			&"boiler":
				var puffs := _make_puff_seeds(BOILER_PUFFS)
				_smoke_anchors.append({
					"kind": SmokeKind.BOILER,
					"pos": at,
					"offset": smoke_count,
					"count": BOILER_PUFFS,
					"range": BOILER_RANGE,
					"dead": flood_y > at.y + Landmark.CORE,
					"puffs": puffs,
				})
				smoke_count += BOILER_PUFFS
			&"embers":
				var puffs := _make_puff_seeds(EMBERS_PUFFS)
				_smoke_anchors.append({
					"kind": SmokeKind.EMBERS,
					"pos": at,
					"offset": smoke_count,
					"count": EMBERS_PUFFS,
					"range": EMBERS_RANGE,
					"dead": flood_y > at.y + Landmark.CORE,
					"puffs": puffs,
				})
				smoke_count += EMBERS_PUFFS
			&"cryo":
				var wall_aabb := _find_wall_aabb(city.generator.get_pois(), at)
				var puffs := _make_puff_seeds(CRYO_PUFFS)
				_mist_anchors.append({
					"kind": MistKind.CRYO,
					"pos": at,
					"aabb": wall_aabb,
					"offset": mist_count,
					"count": CRYO_PUFFS,
					"range": CRYO_RANGE,
					"dead": flood_y > at.y + Landmark.CORE,
					"puffs": puffs,
				})
				mist_count += CRYO_PUFFS
			&"mast":
				var puffs := _make_puff_seeds(SPIRE_PUFFS)
				_storm_anchors.append({
					"pos": at,
					"offset": storm_count,
					"count": SPIRE_PUFFS,
					"range": SPIRE_RANGE,
					"dead": flood_y > at.y + Landmark.CORE,
					"puffs": puffs,
				})
				storm_count += SPIRE_PUFFS

	# Structural POI signatures from generator.get_pois().
	for poi_v in city.generator.get_pois():
		var poi: Dictionary = poi_v
		var kind: StringName = poi.get("kind", &"")
		var aabb: AABB = poi.get("aabb", AABB())
		var center: Vector3 = poi.get("center", aabb.get_center())
		match kind:
			&"floating_island":
				var radius := clampf(maxf(aabb.size.x, aabb.size.z) * 0.46, 11.0, 28.0)
				var puffs := _make_puff_seeds(FLOATING_PUFFS)
				_mist_anchors.append({
					"kind": MistKind.FLOATING,
					"pos": Vector3(center.x, aabb.position.y + 4.0, center.z),
					"aabb": aabb,
					"radius": radius,
					"offset": mist_count,
					"count": FLOATING_PUFFS,
					"range": FLOATING_RANGE,
					"dead": false,
					"puffs": puffs,
				})
				mist_count += FLOATING_PUFFS
			&"island":
				var radius := clampf(maxf(aabb.size.x, aabb.size.z) * 0.42, 8.0, 38.0)
				var puffs := _make_puff_seeds(SURF_PUFFS)
				_mist_anchors.append({
					"kind": MistKind.SURF,
					"pos": Vector3(center.x, maxf(flood_y, 1.0) + 1.5, center.z),
					"aabb": aabb,
					"radius": radius,
					"offset": mist_count,
					"count": SURF_PUFFS,
					"range": SURF_RANGE,
					"dead": false,
					"puffs": puffs,
				})
				mist_count += SURF_PUFFS
			&"ruin_cluster":
				var radius := clampf(maxf(aabb.size.x, aabb.size.z) * 0.36, 9.0, 36.0)
				var puffs := _make_puff_seeds(RUIN_PUFFS)
				_mist_anchors.append({
					"kind": MistKind.RUIN,
					"pos": Vector3(center.x, lerpf(aabb.position.y, aabb.end.y, 0.475), center.z),
					"aabb": aabb,
					"radius": radius,
					"offset": mist_count,
					"count": RUIN_PUFFS,
					"range": RUIN_RANGE,
					"dead": false,
					"puffs": puffs,
				})
				mist_count += RUIN_PUFFS

	# Build batched MultiMeshInstance3D pools only when populated.
	if smoke_count > 0:
		_smoke_mat = _make_mist_mat(TEX_SMOKE_A, TEX_NOISE_B, 1.0, 0.80, 0.03, 0.56, 0.34, 0.22, 0.06, 2)
		_smoke_mm = _make_multimesh(smoke_count)
		_smoke_node = _make_pool_node(&"PoiSootSmoke", _smoke_mm, _smoke_mat, _compute_pool_aabb(_smoke_anchors, 110.0, 12.0, 95.0))
		add_child(_smoke_node)

	if mist_count > 0:
		_mist_mat = _make_mist_mat(TEX_MIST_A, TEX_NOISE_A, 0.0, 0.54, 0.05, 0.48, 0.38, 0.28, 0.03, 2)
		_mist_mm = _make_multimesh(mist_count)
		_mist_node = _make_pool_node(&"PoiPaleMist", _mist_mm, _mist_mat, _compute_pool_aabb(_mist_anchors, 110.0, 20.0, 50.0))
		add_child(_mist_node)

	if storm_count > 0:
		_storm_mat = _make_mist_mat(TEX_SMOKE_B, TEX_NOISE_A, 0.0, 0.60, 0.03, 0.28, 0.38, 0.16, -0.05, 3)
		_storm_mm = _make_multimesh(storm_count)
		_storm_node = _make_pool_node(&"PoiStormCollar", _storm_mm, _storm_mat, _compute_pool_aabb(_storm_anchors, 80.0, 32.0, 55.0))
		add_child(_storm_node)

		_arc_root = Node3D.new()
		_arc_root.name = &"SpireCrownArcs"
		add_child(_arc_root)

	_laid = true


## Advances wind-bent animations, lighting tint, flood submergence checks, and Beacon Spire crown arcs.
func update_state(s: AtmosphereState) -> void:
	if not _laid or s == null or DisplayServer.get_name() == "headless":
		return

	var show_above := not s.underwater
	if _smoke_node != null and is_instance_valid(_smoke_node):
		_smoke_node.visible = show_above
	if _mist_node != null and is_instance_valid(_mist_node):
		_mist_node.visible = show_above
	if _storm_node != null and is_instance_valid(_storm_node):
		_storm_node.visible = show_above
	if _arc_root != null and is_instance_valid(_arc_root):
		_arc_root.visible = show_above
	if s.underwater:
		_last_usec = Time.get_ticks_usec()
		return

	var now := Time.get_ticks_usec()
	var dt := 0.0
	if _last_usec > 0:
		dt = clampf(float(now - _last_usec) * 1e-6, 0.0, 0.1)
	_last_usec = now
	_time += dt

	# Permanent flood submergence check on a 0.5 s cadence (Review Focus #3).
	_flood_clock += dt
	if _flood_clock >= FLOOD_CHECK_INTERVAL:
		_flood_clock = 0.0
		_check_flood_submergence(s.flood_level)

	var wind_xz := Vector3(s.wind_dir.x, 0.0, s.wind_dir.z)
	if wind_xz.length_squared() > 1e-6:
		wind_xz = wind_xz.normalized()
	else:
		wind_xz = Vector3(1.0, 0.0, 0.0)
	var wind_perp := Vector3(-wind_xz.z, 0.0, wind_xz.x)
	var wind_speed := maxf(s.wind_speed, 0.0)

	# Derive coherent scene lighting multipliers from AtmosphereState.
	var sun_up := clampf(s.sun_dir.y * 2.5 + 0.18, 0.0, 1.0)
	var sun_white := _smoothstep(0.0, 0.25, s.sun_dir.y)
	var day_tint := s.ambient_color.lerp(s.sun_color, sun_up * 0.55)
	var daylight := clampf(s.ambient_energy * 0.42 + s.sun_energy * 0.45 * sun_up, 0.10, 1.25)
	var sky_lit := s.cloud0_hi.lerp(s.fog_world_color, 0.22)
	var sky_base := s.cloud0_base.lerp(s.cloud0_shadow, 0.35 + s.cloud_darkness * 0.35)
	var fog_tint := s.fog_world_color
	var flood_clip := s.flood_level - 0.15

	if _smoke_mm != null and _smoke_mat != null:
		_smoke_mat.set_shader_parameter(&"flood_y", flood_clip)
		_smoke_mat.set_shader_parameter(&"rim_color", s.cloud0_rim.lerp(s.sun_color, 0.5 * sun_white) * clampf(daylight, 0.14, 1.15))
		_update_smoke_pool(s, wind_xz, wind_perp, wind_speed, day_tint, daylight)

	if _mist_mm != null and _mist_mat != null:
		_mist_mat.set_shader_parameter(&"flood_y", flood_clip)
		_mist_mat.set_shader_parameter(&"rim_color", s.cloud0_rim.lerp(s.sun_color, 0.4 * sun_white) * clampf(daylight, 0.12, 1.2))
		_update_mist_pool(s, wind_xz, wind_perp, wind_speed, sky_lit, sky_base, fog_tint, daylight, sun_white)

	if _storm_mm != null and _storm_mat != null:
		_storm_mat.set_shader_parameter(&"flood_y", flood_clip)
		var storm_light := clampf(daylight, 0.10, 1.0)
		var storm_base := Color(0.11, 0.12, 0.20).lerp(s.cloud0_shadow, 0.25) * lerpf(0.28, 1.0, storm_light)
		var storm_lit := Color(0.24, 0.26, 0.40).lerp(s.sky_top, 0.28) * lerpf(0.26, 1.05, storm_light)
		_storm_mat.set_shader_parameter(&"base_color", storm_base)
		_storm_mat.set_shader_parameter(&"lit_color", storm_lit)
		_storm_mat.set_shader_parameter(&"rim_color", Color(0.52, 0.62, 0.92).lerp(s.cloud0_rim, 0.22) * lerpf(0.14, 1.0, storm_light))
		_update_storm_pool(s, wind_xz, wind_perp, wind_speed)
		_update_crown_arcs(s, dt)


## Releases all MultiMesh pools, crown arcs, and anchor state cleanly on restart.
func clear() -> void:
	_laid = false
	_time = 0.0
	_last_usec = 0
	_flood_clock = 0.0
	_arc_timer = 3.0

	for node: Node in [_smoke_node, _mist_node, _storm_node, _arc_root]:
		if node != null and is_instance_valid(node):
			if node.get_parent() == self:
				remove_child(node)
			node.free()

	_smoke_node = null
	_smoke_mm = null
	_smoke_mat = null
	_smoke_anchors.clear()

	_mist_node = null
	_mist_mm = null
	_mist_mat = null
	_mist_anchors.clear()

	_storm_node = null
	_storm_mm = null
	_storm_mat = null
	_storm_anchors.clear()

	_arc_root = null


func _check_flood_submergence(flood_level: float) -> void:
	for anchor: Dictionary in _smoke_anchors:
		if not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y + Landmark.CORE:
				anchor.dead = true

	for anchor: Dictionary in _mist_anchors:
		if int(anchor.kind) == MistKind.CRYO and not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y + Landmark.CORE:
				anchor.dead = true

	for anchor: Dictionary in _storm_anchors:
		if not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y + Landmark.CORE:
				anchor.dead = true


func _update_smoke_pool(s: AtmosphereState, wind_xz: Vector3, wind_perp: Vector3,
		wind_speed: float, day_tint: Color, daylight: float) -> void:
	var charcoal := Color(0.20, 0.20, 0.23) * lerpf(0.65, 1.05, clampf(daylight, 0.0, 1.0))
	var charcoal_hi := Color(0.42, 0.40, 0.39).lerp(day_tint * 0.52, 0.42)
	var furnace_glow := Color(1.22, 0.52, 0.18)
	var ember_wisp := Color(0.72, 0.68, 0.64).lerp(day_tint * 0.88, 0.35)
	var ember_warm := Color(0.98, 0.70, 0.44)

	for anchor: Dictionary in _smoke_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos

		if bool(anchor.dead):
			_hide_anchor(_smoke_mm, base_idx, puffs)
			continue

		var dist_fade := _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
		if dist_fade <= 0.004:
			_hide_anchor(_smoke_mm, base_idx, puffs)
			continue

		var kind: int = anchor.kind
		if kind == SmokeKind.BOILER:
			var cycle_rate := 0.085 + minf(wind_speed, 16.0) * 0.003
			var bend_max := 14.0 + minf(wind_speed, 32.0) * 2.4
			for i in count:
				var p: Dictionary = puffs[i]
				var phase: float = p.phase
				var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.03, 1.0)
				var env := _smoothstep(0.0, 0.10, t) * (1.0 - _smoothstep(0.72, 1.0, t))
				var alpha := env * dist_fade * 0.94
				if alpha <= 0.004:
					_hide_instance(_smoke_mm, base_idx + i, phase)
					continue

				var sway := sin(_time * (0.45 + float(p.freq) * 0.2) + phase) * (0.6 + t * 5.2)
				var bend := pow(t, 1.55) * bend_max
				var pos := origin + Vector3(0.0, 1.4 + t * 68.0, 0.0) + wind_xz * bend + wind_perp * sway
				var sc := lerpf(3.5, 16.5, pow(t, 0.85)) * float(p.scale_mul)
				var col := charcoal.lerp(charcoal_hi, _smoothstep(0.18, 0.78, t))
				# Subtle warm furnace underglow on the lowest ~2 puffs above the boiler mouth.
				if t < 0.20:
					var glow_k := (1.0 - t / 0.20)
					var flicker := 0.82 + 0.18 * sin(_time * 6.5 + phase * 3.0)
					col = col.lerp(furnace_glow, glow_k * glow_k * 0.62 * flicker)
				col.a = 1.0
				_set_instance(_smoke_mm, base_idx + i, pos, sc, Color(phase, t * 0.85, _smoothstep(0.25, 0.9, t), alpha), col)
		else:
			# Sunken island embers: slender warm pale-grey wisps (BotW campfire notation).
			var cycle_rate := 0.12 + minf(wind_speed, 14.0) * 0.004
			var bend_max := 4.5 + wind_speed * 0.95
			for i in count:
				var p: Dictionary = puffs[i]
				var phase: float = p.phase
				var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.04, 1.0)
				var env := _smoothstep(0.0, 0.12, t) * (1.0 - _smoothstep(0.68, 1.0, t))
				var alpha := env * dist_fade * 0.62
				if alpha <= 0.004:
					_hide_instance(_smoke_mm, base_idx + i, phase)
					continue

				var sway := sin(_time * (0.75 + float(p.freq) * 0.25) + phase) * (0.25 + t * 1.8)
				var bend := pow(t, 1.45) * bend_max
				var pos := origin + Vector3(0.0, 0.8 + t * 28.0, 0.0) + wind_xz * bend + wind_perp * sway
				var sc := lerpf(1.2, 5.5, pow(t, 0.9)) * float(p.scale_mul)
				var col := ember_wisp
				if t < 0.24:
					col = col.lerp(ember_warm, (1.0 - t / 0.24) * 0.55)
				col.a = 1.0
				_set_instance(_smoke_mm, base_idx + i, pos, sc, Color(phase, t * 0.9, 0.5, alpha), col)


func _update_mist_pool(s: AtmosphereState, wind_xz: Vector3, wind_perp: Vector3,
		wind_speed: float, sky_lit: Color, sky_base: Color, fog_tint: Color, daylight: float, sun_white: float) -> void:
	var frost_col := Color(0.68, 0.90, 1.0).lerp(sky_lit, 0.22) * lerpf(0.38, 1.0, sun_white)
	var halo_col := sky_lit.lerp(Color.WHITE, 0.25 * sun_white) * lerpf(0.42, 1.0, sun_white)
	var surf_col := Color(0.84, 0.92, 0.98).lerp(fog_tint, 0.35) * lerpf(0.55, 1.08, clampf(daylight, 0.0, 1.0))
	var canyon_col := fog_tint.lerp(sky_base, 0.32)

	for anchor: Dictionary in _mist_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos
		var kind: int = anchor.kind

		if bool(anchor.dead):
			_hide_anchor(_mist_mm, base_idx, puffs)
			continue

		var dist_fade := _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
		if dist_fade <= 0.004:
			_hide_anchor(_mist_mm, base_idx, puffs)
			continue

		var aabb: AABB = anchor.aabb
		match kind:
			MistKind.CRYO:
				# Cascading pale-glacial frost vapor pushed cleanly outside both seawall faces down to waterline.
				var water_y := maxf(s.flood_level, 0.0) + 1.2
				var cycle_rate := 0.14
				var wall_n := Vector3.RIGHT if aabb.size.x <= aabb.size.z else Vector3.BACK
				var wall_t := Vector3.BACK if aabb.size.x <= aabb.size.z else Vector3.RIGHT
				var half_thick := (aabb.size.x if aabb.size.x <= aabb.size.z else aabb.size.z) * 0.5
				var long_half := (aabb.size.z if aabb.size.x <= aabb.size.z else aabb.size.x) * 0.42
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.03, 1.0)
					var env := _smoothstep(0.0, 0.08, t) * (1.0 - _smoothstep(0.76, 1.0, t))
					var alpha := env * dist_fade * 0.90
					if alpha <= 0.004:
						_hide_instance(_mist_mm, base_idx + i, phase)
						continue

					var side := 1.0 if (i % 2 == 0) else -1.0
					var y := lerpf(origin.y + 1.5, water_y, pow(t, 0.78))
					var outward := half_thick + 3.0 + pow(t, 0.85) * 11.0 + float(p.rad_t) * 3.0
					var along := sin(float(p.angle) + _time * 0.07) * minf(lerpf(14.0, 26.0, t), maxf(long_half, 14.0))
					var drift := wind_xz * (pow(t, 1.35) * (3.5 + minf(wind_speed, 16.0) * 0.95))
					var pos := Vector3(origin.x, y, origin.z) + wall_n * (side * outward) + wall_t * along + drift
					var sc := lerpf(8.5, 19.0, t) * float(p.scale_mul)
					var col := frost_col
					col.a = 1.0
					_set_instance(_mist_mm, base_idx + i, pos, sc, Color(phase, t * 0.62, 0.65, alpha), col)

			MistKind.FLOATING:
				# Wide sunlit cloud/mist halo orbiting/cradling the underside collar with wispy downwind tails.
				var flood_fade := 1.0 - _smoothstep(aabb.end.y - 6.0, aabb.end.y + 4.0, s.flood_level)
				if flood_fade <= 0.004:
					_hide_anchor(_mist_mm, base_idx, puffs)
					continue
				var radius: float = float(anchor.radius)
				var tail_len := 8.0 + minf(wind_speed, 18.0) * 1.45
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var ang := float(p.angle) + _time * (0.045 + float(p.freq) * 0.015)
					var ring := Vector3(cos(ang), 0.0, sin(ang)) * (radius * lerpf(0.76, 1.18, float(p.rad_t)))
					var downwind_bias := maxf(ring.normalized().dot(wind_xz), 0.0)
					var tail := wind_xz * (downwind_bias * tail_len * (0.45 + 0.55 * float(p.rad_t)))
					var bob := sin(_time * 0.35 + phase) * 2.2 + (float(p.rad_t) - 0.5) * 4.5
					var pos := origin + ring + tail + Vector3(0.0, bob, 0.0)
					var sc := lerpf(14.0, 26.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * lerpf(0.46, 0.72, 1.0 - downwind_bias * 0.35)
					if alpha <= 0.004:
						_hide_instance(_mist_mm, base_idx + i, phase)
						continue
					var col := halo_col
					col.a = 1.0
					_set_instance(_mist_mm, base_idx + i, pos, sc, Color(phase, 0.14 + downwind_bias * 0.25, 0.72, alpha), col)

			MistKind.SURF:
				# Low coastal surf mist ringing the waterline; fades cleanly once flood submerges the island crest.
				var crest_y := aabb.end.y - 2.0
				var flood_fade := 1.0 - _smoothstep(crest_y - 4.0, crest_y, s.flood_level)
				if flood_fade <= 0.004:
					_hide_anchor(_mist_mm, base_idx, puffs)
					continue
				var water_y := maxf(s.flood_level, 1.0) + 1.5
				var radius: float = float(anchor.radius)
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var ang := float(p.angle) + _time * 0.055
					var breathe := 1.0 + 0.08 * sin(_time * 0.55 + phase)
					var ring := Vector3(cos(ang), 0.0, sin(ang)) * (radius * breathe)
					var drift := wind_xz * (sin(_time * 0.3 + phase) * 1.4 + minf(wind_speed, 12.0) * 0.22)
					var pos := Vector3(origin.x, water_y + sin(_time * 0.4 + phase) * 0.45, origin.z) + ring + drift
					var sc := lerpf(4.0, 8.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * (0.48 + 0.16 * sin(_time * 0.5 + phase * 1.7))
					if alpha <= 0.004:
						_hide_instance(_mist_mm, base_idx + i, phase)
						continue
					var col := surf_col
					col.a = 1.0
					_set_instance(_mist_mm, base_idx + i, pos, sc, Color(phase, 0.22, 0.5, alpha), col)

			MistKind.RUIN:
				# Slow-drifting urban canyon mist nestled at 0.35..0.60 of cluster height; fades as Day-3 flood submerges it.
				var band_lo := aabb.position.y + aabb.size.y * 0.35
				var band_hi := aabb.position.y + aabb.size.y * 0.60
				var flood_fade := 1.0 - _smoothstep(band_lo, aabb.position.y + aabb.size.y * 0.72, s.flood_level)
				if flood_fade <= 0.004:
					_hide_anchor(_mist_mm, base_idx, puffs)
					continue
				var radius: float = float(anchor.radius)
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var drift_cycle := sin(_time * (0.09 + float(p.freq) * 0.03) + phase)
					var ang := float(p.angle) + _time * 0.018
					var offset_xz := Vector3(cos(ang), 0.0, sin(ang)) * (radius * float(p.rad_t))
					offset_xz += wind_xz * (drift_cycle * 6.5) + wind_perp * (cos(_time * 0.07 + phase) * 3.5)
					var y := lerpf(band_lo, band_hi, float(p.height_t)) + sin(_time * 0.16 + phase) * 1.8
					var pos := Vector3(origin.x, y, origin.z) + offset_xz
					var sc := lerpf(12.0, 24.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * 0.44
					if alpha <= 0.004:
						_hide_instance(_mist_mm, base_idx + i, phase)
						continue
					var col := canyon_col
					col.a = 1.0
					_set_instance(_mist_mm, base_idx + i, pos, sc, Color(phase, 0.20, 0.60, alpha), col)


func _update_storm_pool(s: AtmosphereState, wind_xz: Vector3, _wind_perp: Vector3, wind_speed: float) -> void:
	for anchor: Dictionary in _storm_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos

		if bool(anchor.dead):
			_hide_anchor(_storm_mm, base_idx, puffs)
			continue

		var dist_fade := _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
		if dist_fade <= 0.004:
			_hide_anchor(_storm_mm, base_idx, puffs)
			continue

		var swirl_speed := 0.22 + minf(wind_speed, 20.0) * 0.012
		var lean := wind_xz * minf(wind_speed * 0.55, 10.0)
		for i in count:
			var p: Dictionary = puffs[i]
			var phase: float = p.phase
			var ang := float(p.angle) + _time * swirl_speed * (0.78 + float(p.freq) * 0.35)
			var h_t: float = float(p.height_t)
			var y_off := lerpf(-12.0, 18.0, h_t) + sin(_time * 0.4 + phase) * 2.0
			var ring_r := lerpf(2.0, 20.0, float(p.rad_t)) * (1.0 - absf(h_t - 0.45) * 0.35)
			var pos := origin + Vector3(cos(ang) * ring_r, y_off, sin(ang) * ring_r) + lean * h_t
			var sc := lerpf(22.0, 36.0, float(p.scale_t)) * float(p.scale_mul)
			var alpha := dist_fade * lerpf(0.54, 0.80, 1.0 - h_t * 0.25)
			_set_instance(_storm_mm, base_idx + i, pos, sc, Color(phase, 0.16 + 0.18 * sin(_time * 0.3 + phase), 0.35, alpha), Color.WHITE)


func _update_crown_arcs(s: AtmosphereState, dt: float) -> void:
	if _arc_root == null or not is_instance_valid(_arc_root) or s.underwater:
		return
	_arc_timer -= dt
	if _arc_timer > 0.0:
		return
	_arc_timer = _rng.randf_range(ARC_INTERVAL_MIN, ARC_INTERVAL_MAX)
	for anchor: Dictionary in _storm_anchors:
		if bool(anchor.dead):
			continue
		var origin: Vector3 = anchor.pos
		if s.cam_pos.distance_to(origin) > float(anchor.range):
			continue
		var radius := _rng.randf_range(ARC_RADIUS_MIN, ARC_RADIUS_MAX)
		LightningBolt.spawn_crown_arc(_arc_root, origin, radius, s.flood_level)


func _make_puff_seeds(count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in count:
		out.append({
			"slot": float(i) / maxf(float(count), 1.0),
			"phase": _rng.randf_range(0.05, TAU),
			"angle": (TAU * float(i) / maxf(float(count), 1.0)) + _rng.randf_range(-0.35, 0.35),
			"freq": _rng.randf_range(0.65, 1.45),
			"jitter": _rng.randf_range(-1.0, 1.0),
			"rad_t": _rng.randf_range(0.25, 1.0),
			"height_t": clampf((float(i) + 0.5) / maxf(float(count), 1.0) + _rng.randf_range(-0.12, 0.12), 0.0, 1.0),
			"scale_t": _rng.randf(),
			"scale_mul": _rng.randf_range(0.86, 1.16),
		})
	return out


func _make_mist_mat(puff_tex: Texture2D, noise_tex: Texture2D, use_puff_rgb: float,
		opacity: float, erode_amount: float, erode_strength: float, erode_softness: float,
		rim_strength: float, spin_speed: float, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = priority
	mat.set_shader_parameter(&"puff_tex", puff_tex)
	mat.set_shader_parameter(&"noise_tex", noise_tex)
	mat.set_shader_parameter(&"base_color", Color(0.85, 0.87, 0.92))
	mat.set_shader_parameter(&"lit_color", Color(1.0, 0.98, 0.95))
	mat.set_shader_parameter(&"rim_color", Color(1.0, 0.95, 0.86))
	mat.set_shader_parameter(&"rim_strength", rim_strength)
	mat.set_shader_parameter(&"use_puff_rgb", use_puff_rgb)
	mat.set_shader_parameter(&"opacity", opacity)
	mat.set_shader_parameter(&"emissive_gain", 1.0)
	mat.set_shader_parameter(&"use_instance_custom", 1.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"noise_scale", 1.25)
	mat.set_shader_parameter(&"scroll_speed", Vector2(0.025, -0.018))
	mat.set_shader_parameter(&"noise_influence", 0.62)
	mat.set_shader_parameter(&"erode_amount", erode_amount)
	mat.set_shader_parameter(&"erode_strength", erode_strength)
	mat.set_shader_parameter(&"erode_softness", erode_softness)
	mat.set_shader_parameter(&"spin_speed", spin_speed)
	mat.set_shader_parameter(&"rotate_by_phase", 1.0)
	mat.set_shader_parameter(&"soft_fade_dist", 2.8)
	mat.set_shader_parameter(&"near_fade_start", 1.5)
	mat.set_shader_parameter(&"near_fade_end", 4.5)
	mat.set_shader_parameter(&"water_fade_dist", 0.55)
	return mat


func _make_multimesh(count: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0.1, 1.0, 0.0, 0.0))
	return mm


func _make_pool_node(node_name: StringName, mm: MultiMesh, mat: ShaderMaterial, bounds: AABB) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = bounds
	return node


func _compute_pool_aabb(anchors: Array[Dictionary], pad_xz: float, pad_down: float, pad_up: float) -> AABB:
	var has_any := false
	var box := AABB()
	for anchor: Dictionary in anchors:
		var a: AABB
		if anchor.has("aabb"):
			a = anchor.aabb
		else:
			var p: Vector3 = anchor.pos
			a = AABB(p, Vector3.ZERO)
		a.position -= Vector3(pad_xz, pad_down, pad_xz)
		a.size += Vector3(pad_xz * 2.0, pad_down + pad_up, pad_xz * 2.0)
		if not has_any:
			box = a
			has_any = true
		else:
			box = box.merge(a)
	return box if has_any else AABB(Vector3(-1200.0, -50.0, -1200.0), Vector3(2400.0, 600.0, 2400.0))


func _set_instance(mm: MultiMesh, idx: int, pos: Vector3, scale_val: float, custom: Color, col: Color) -> void:
	mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(scale_val, scale_val, 1.0)), pos))
	mm.set_instance_custom_data(idx, custom)
	mm.set_instance_color(idx, col)


func _hide_instance(mm: MultiMesh, idx: int, phase: float) -> void:
	mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	mm.set_instance_custom_data(idx, Color(maxf(phase, 0.01), 1.0, 0.0, 0.0))


func _hide_anchor(mm: MultiMesh, base_idx: int, puffs: Array) -> void:
	for i in puffs.size():
		var p: Dictionary = puffs[i]
		_hide_instance(mm, base_idx + i, float(p.phase))


static func _find_wall_aabb(pois: Array, at: Vector3) -> AABB:
	var best_box := AABB(at - Vector3(12.0, 2.0, 12.0), Vector3(24.0, 6.0, 24.0))
	var best_dist := INF
	for poi_v in pois:
		var poi: Dictionary = poi_v
		if poi.get("kind", &"") != &"wall":
			continue
		var aabb: AABB = poi.get("aabb", AABB())
		var d := aabb.get_center().distance_to(at)
		if d < best_dist:
			best_dist = d
			best_box = aabb
	return best_box


static func _range_fade(dist: float, end_range: float) -> float:
	if dist >= end_range:
		return 0.0
	var start_range := end_range * 0.80
	if dist <= start_range:
		return 1.0
	var t := (dist - start_range) / maxf(end_range - start_range, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 1e-5), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
