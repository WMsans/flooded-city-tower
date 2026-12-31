class_name PoiAtmosphere
extends Node3D
## Batched natural atmospheric notation for all 6 major archipelago POIs (BotW Effect_Smoke pipeline):
##   1. Soot smoke pool (billow_noise_soft + wisp_noise_b + smoke_curl_normal): Freighter boiler plumes + sunken island embers.
##   2. Pale mist / cloud halo pool (billow_noise_soft + wisp_noise_a + smoke_curl_normal): Seawall cryo cascade,
##      floating island halos, sunken island surf mist, and skyline ruin-cluster canyon mist.
##   3. Storm collar pool (cloud_noise_a + wisp_noise_a + smoke_curl_normal) + periodic crown arcs: Beacon Spire storm crown.
##
## Spawned directly from city.generator.get_pois() and city.landmarks.plan (independent of 40 m chunk load).

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const TEX_BILLOW_SOFT := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const TEX_WISP_A := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const TEX_WISP_B := preload("res://game/look/atmosphere/textures/wisp_noise_b.png")
const TEX_CURL := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")
const TEX_NOISE_A := preload("res://game/look/atmosphere/textures/cloud_noise_a.png")

const FLOOD_CHECK_INTERVAL := 0.5

# Overlapping puff counts per anchor (calibrated for continuous airy BotW volumes)
const BOILER_PUFFS := 36
const EMBERS_PUFFS := 26
const CRYO_PUFFS := 34
const FLOATING_PUFFS := 24
const SURF_PUFFS := 14
const RUIN_PUFFS := 16
const SPIRE_PUFFS := 28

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
var _city: CityWorld
var _laid := false
var _time := 0.0
var _pool_time := -1.0
var _last_usec := 0
var _flood_clock := 0.0
var _arc_timer := 3.0

var _smoke_node: MultiMeshInstance3D
var _smoke_mm: MultiMesh
var _smoke_mat: ShaderMaterial
var _smoke_anchors: Array[Dictionary] = []
var _smoke_buf: PackedFloat32Array

var _mist_node: MultiMeshInstance3D
var _mist_mm: MultiMesh
var _mist_mat: ShaderMaterial
var _mist_anchors: Array[Dictionary] = []
var _mist_buf: PackedFloat32Array

var _storm_node: MultiMeshInstance3D
var _storm_mm: MultiMesh
var _storm_mat: ShaderMaterial
var _storm_anchors: Array[Dictionary] = []
var _storm_buf: PackedFloat32Array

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

	_city = city
	_rng.seed = int(city.run_seed) ^ 0x504F4941
	_last_usec = Time.get_ticks_usec()
	_arc_timer = _rng.randf_range(ARC_INTERVAL_MIN, ARC_INTERVAL_MAX)

	var smoke_count := 0
	var mist_count := 0
	var storm_count := 0

	var flood_y := city.flood.level if city.flood != null else 0.0

	# Landmark-tied signatures from landmarks.plan (independent of chunk streaming).
	for i in city.landmarks.plan.size():
		var entry: Dictionary = city.landmarks.plan[i]
		var kind: StringName = entry.get("kind", &"")
		var at: Vector3 = entry.get("at", Vector3.ZERO)
		match kind:
			&"boiler":
				var puffs := _make_puff_seeds(BOILER_PUFFS)
				_smoke_anchors.append({
					"kind": SmokeKind.BOILER,
					"plan_idx": i,
					"pos": at,
					"offset": smoke_count,
					"count": BOILER_PUFFS,
					"range": BOILER_RANGE,
					"dead": flood_y > at.y + Landmarks.DROWN_HEIGHT,
					"paused": false,
					"puffs": puffs,
				})
				smoke_count += BOILER_PUFFS
			&"embers":
				var puffs := _make_puff_seeds(EMBERS_PUFFS)
				_smoke_anchors.append({
					"kind": SmokeKind.EMBERS,
					"plan_idx": i,
					"pos": at,
					"offset": smoke_count,
					"count": EMBERS_PUFFS,
					"range": EMBERS_RANGE,
					"dead": flood_y > at.y + Landmarks.DROWN_HEIGHT,
					"paused": false,
					"puffs": puffs,
				})
				smoke_count += EMBERS_PUFFS
			&"cryo":
				var wall_aabb := _find_wall_aabb(city.generator.get_pois(), at)
				var puffs := _make_puff_seeds(CRYO_PUFFS)
				var cryo_pos := Vector3(at.x, maxf(at.y, flood_y), at.z)
				_mist_anchors.append({
					"kind": MistKind.CRYO,
					"plan_idx": i,
					"pos": cryo_pos,
					"aabb": wall_aabb,
					"offset": mist_count,
					"count": CRYO_PUFFS,
					"range": CRYO_RANGE,
					"dead": false,
					"puffs": puffs,
				})
				mist_count += CRYO_PUFFS
			&"mast":
				var puffs := _make_puff_seeds(SPIRE_PUFFS)
				_storm_anchors.append({
					"plan_idx": i,
					"pos": at,
					"offset": storm_count,
					"count": SPIRE_PUFFS,
					"range": SPIRE_RANGE,
					"dead": flood_y > at.y + Landmarks.DROWN_HEIGHT,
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
		_smoke_mat = _make_mist_mat(
			TEX_BILLOW_SOFT, TEX_WISP_B, Vector2(0.02, -0.09), Vector2(-0.015, -0.055),
			0.90, 0.02, 0.34, 0.46, 0.16, 0.04, 0.10, 6.0, 2, 0.56
		)
		_smoke_mm = _make_multimesh(smoke_count)
		_smoke_buf = _make_buffer(smoke_count)
		_smoke_mm.buffer = _smoke_buf
		_smoke_node = _make_pool_node(&"PoiSootSmoke", _smoke_mm, _smoke_mat, _compute_pool_aabb(_smoke_anchors, 130.0, 14.0, 120.0))
		add_child(_smoke_node)

	if mist_count > 0:
		_mist_mat = _make_mist_mat(
			TEX_BILLOW_SOFT, TEX_WISP_A, Vector2(0.03, 0.025), Vector2(-0.02, 0.015),
			0.78, 0.03, 0.34, 0.48, 0.24, 0.02, 0.09, 7.5, 2, 0.72
		)
		_mist_mm = _make_multimesh(mist_count)
		_mist_buf = _make_buffer(mist_count)
		_mist_mm.buffer = _mist_buf
		_mist_node = _make_pool_node(&"PoiPaleMist", _mist_mm, _mist_mat, _compute_pool_aabb(_mist_anchors, 130.0, 24.0, 65.0))
		add_child(_mist_node)

	if storm_count > 0:
		_storm_mat = _make_mist_mat(
			TEX_NOISE_A, TEX_WISP_A, Vector2(0.045, -0.025), Vector2(-0.03, 0.02),
			0.86, 0.02, 0.28, 0.48, 0.18, -0.035, 0.10, 10.0, 3, 0.54
		)
		_storm_mm = _make_multimesh(storm_count)
		_storm_buf = _make_buffer(storm_count)
		_storm_mm.buffer = _storm_buf
		_storm_node = _make_pool_node(&"PoiStormCollar", _storm_mm, _storm_mat, _compute_pool_aabb(_storm_anchors, 95.0, 38.0, 70.0))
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

	_sync_live_landmarks()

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

	# The plumes drift at 0.08-0.13 cycles a second: a 30 Hz buffer refresh is visually identical and
	# costs a fraction of the per-frame GDScript math, especially uncapped.
	var pool_due := _pool_time < 0.0 or _time - _pool_time >= 0.0333
	if pool_due:
		_pool_time = _time
		var cam := get_viewport().get_camera_3d()
		var frustum: Array[Plane] = cam.get_frustum() if cam != null else ([] as Array[Plane])

		if _smoke_mm != null and _smoke_mat != null:
			if _update_smoke_pool(s, wind_xz, wind_perp, wind_speed, day_tint, daylight, frustum):
				_smoke_mm.buffer = _smoke_buf

		if _mist_mm != null and _mist_mat != null:
			if _update_mist_pool(s, wind_xz, wind_perp, wind_speed, sky_lit, sky_base, fog_tint, daylight, sun_white, frustum):
				_mist_mm.buffer = _mist_buf

		if _storm_mm != null and _storm_mat != null:
			if _update_storm_pool(s, wind_xz, wind_perp, wind_speed, frustum):
				_storm_mm.buffer = _storm_buf

	if _smoke_mat != null:
		_smoke_mat.set_shader_parameter(&"flood_y", flood_clip)
		_smoke_mat.set_shader_parameter(&"rim_color", s.cloud0_rim.lerp(s.sun_color, 0.5 * sun_white) * clampf(daylight, 0.14, 1.15))
	if _mist_mat != null:
		_mist_mat.set_shader_parameter(&"flood_y", flood_clip)
		_mist_mat.set_shader_parameter(&"rim_color", s.cloud0_rim.lerp(s.sun_color, 0.4 * sun_white) * clampf(daylight, 0.12, 1.2))
	if _storm_mat != null:
		_storm_mat.set_shader_parameter(&"flood_y", flood_clip)
		var storm_light := clampf(daylight, 0.10, 1.0)
		var storm_base := Color(0.06, 0.07, 0.14).lerp(s.cloud0_shadow, 0.22) * lerpf(0.26, 1.0, storm_light)
		var storm_lit := Color(0.18, 0.21, 0.34).lerp(s.sky_top, 0.22) * lerpf(0.26, 1.02, storm_light)
		_storm_mat.set_shader_parameter(&"base_color", storm_base)
		_storm_mat.set_shader_parameter(&"lit_color", storm_lit)
		_storm_mat.set_shader_parameter(&"rim_color", Color(0.52, 0.62, 0.92).lerp(s.cloud0_rim, 0.22) * lerpf(0.14, 1.0, storm_light))
	if _storm_anchors.size() > 0:
		_update_crown_arcs(s, dt)


## Releases all MultiMesh pools, crown arcs, and anchor state cleanly on restart.
func clear() -> void:
	_city = null
	_laid = false
	_time = 0.0
	_pool_time = -1.0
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
	_smoke_buf = PackedFloat32Array()

	_mist_node = null
	_mist_mm = null
	_mist_mat = null
	_mist_anchors.clear()
	_mist_buf = PackedFloat32Array()

	_storm_node = null
	_storm_mm = null
	_storm_mat = null
	_storm_anchors.clear()
	_storm_buf = PackedFloat32Array()

	_arc_root = null


func _sync_live_landmarks() -> void:
	if _city == null or not is_instance_valid(_city) or _city.landmarks == null:
		return
	for anchor: Dictionary in _smoke_anchors:
		var idx := int(anchor.get("plan_idx", -1))
		if idx < 0:
			continue
		var toy := _city.landmarks.live_toy(idx)
		if toy != null:
			anchor["seen_live"] = true
			var pos := toy.global_position
			anchor.pos = pos
			if _smoke_node != null and is_instance_valid(_smoke_node) and not _smoke_node.custom_aabb.has_point(pos):
				_smoke_node.custom_aabb = _smoke_node.custom_aabb.expand(pos)
			if toy is BlazingBrazier:
				anchor.paused = not (toy as BlazingBrazier).is_lit()
		elif bool(anchor.get("seen_live", false)):
			anchor.dead = true
	for anchor: Dictionary in _mist_anchors:
		if int(anchor.kind) != MistKind.CRYO:
			continue
		var idx := int(anchor.get("plan_idx", -1))
		if idx < 0:
			continue
		var toy := _city.landmarks.live_toy(idx)
		if toy != null:
			anchor["seen_live"] = true
			var pos := toy.global_position
			anchor.pos = pos
			if _mist_node != null and is_instance_valid(_mist_node) and not _mist_node.custom_aabb.has_point(pos):
				_mist_node.custom_aabb = _mist_node.custom_aabb.expand(pos)
		elif bool(anchor.get("seen_live", false)):
			anchor.dead = true
	for anchor: Dictionary in _storm_anchors:
		var idx := int(anchor.get("plan_idx", -1))
		if idx < 0:
			continue
		var toy := _city.landmarks.live_toy(idx)
		if toy != null:
			anchor["seen_live"] = true
			var pos := toy.global_position
			anchor.pos = pos
			if _storm_node != null and is_instance_valid(_storm_node) and not _storm_node.custom_aabb.has_point(pos):
				_storm_node.custom_aabb = _storm_node.custom_aabb.expand(pos)
		elif bool(anchor.get("seen_live", false)):
			anchor.dead = true


func _check_flood_submergence(flood_level: float) -> void:
	for anchor: Dictionary in _smoke_anchors:
		if not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y + Landmarks.DROWN_HEIGHT:
				anchor.dead = true

	for anchor: Dictionary in _mist_anchors:
		if int(anchor.kind) == MistKind.CRYO and not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y:
				anchor.pos = Vector3(at.x, flood_level, at.z)

	for anchor: Dictionary in _storm_anchors:
		if not bool(anchor.dead):
			var at: Vector3 = anchor.pos
			if flood_level > at.y + Landmarks.DROWN_HEIGHT:
				anchor.dead = true


func _update_smoke_pool(s: AtmosphereState, wind_xz: Vector3, wind_perp: Vector3,
		wind_speed: float, day_tint: Color, daylight: float, frustum: Array[Plane]) -> bool:
	var buf := _smoke_buf
	var changed := false
	var day_mul := lerpf(0.30, 1.02, clampf(daylight, 0.0, 1.0))
	var charcoal := Color(0.055, 0.06, 0.075) * day_mul
	var charcoal_hi := Color(0.20, 0.20, 0.22).lerp(day_tint * 0.28, 0.26) * lerpf(0.32, 1.0, clampf(daylight, 0.0, 1.0))
	var furnace_glow := Color(1.22, 0.48, 0.16)
	var ember_soot := Color(0.14, 0.12, 0.11) * day_mul
	var ember_cream := Color(0.62, 0.63, 0.56).lerp(day_tint * 0.72, 0.28) * lerpf(0.30, 1.02, clampf(daylight, 0.0, 1.0))
	var ember_warm := Color(0.98, 0.66, 0.36)

	for anchor: Dictionary in _smoke_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos
		var visible := not bool(anchor.dead) and not bool(anchor.get("paused", false))
		var dist_fade := 0.0
		if visible:
			dist_fade = _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
			visible = dist_fade > 0.004
		if visible and not frustum.is_empty():
			var kind_r: int = anchor.kind
			var c := origin + Vector3(0.0, 36.0 if kind_r == SmokeKind.BOILER else 18.0, 0.0)
			visible = _in_frustum(frustum, c, 125.0 if kind_r == SmokeKind.BOILER else 62.0)
		if not visible:
			if bool(anchor.get("shown", true)):
				_hide_anchor_buf(buf, base_idx, puffs)
				anchor["shown"] = false
				changed = true
			continue
		anchor["shown"] = true
		changed = true

		var kind: int = anchor.kind
		if kind == SmokeKind.BOILER:
			var cycle_rate := 0.078 + minf(wind_speed, 16.0) * 0.003
			var bend_max := 14.0 + minf(wind_speed, 32.0) * 2.4
			for i in count:
				var p: Dictionary = puffs[i]
				var phase: float = p.phase
				var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.025, 1.0)
				var env := _smoothstep(0.0, 0.10, t) * (1.0 - _smoothstep(0.76, 1.0, t))
				var alpha := env * dist_fade * 0.76
				if alpha <= 0.003:
					_hide_instance_buf(buf, base_idx + i, phase)
					continue

				var curl := _curl_drift(_time, phase, float(p.freq), 0.7 + t * 5.2, wind_xz, wind_perp)
				var bend := pow(t, 1.55) * bend_max
				var pos := origin + Vector3(0.0, 1.2 + t * 78.0, 0.0) + wind_xz * bend + curl
				var sc := lerpf(6.5, 28.0, pow(t, 0.85)) * float(p.scale_mul)
				var col := charcoal.lerp(charcoal_hi, _smoothstep(0.20, 0.84, t))
				# Subtle warm furnace underglow right above the boiler mouth.
				if t < 0.22:
					var glow_k := 1.0 - t / 0.22
					var flicker := 0.84 + 0.16 * sin(_time * 6.5 + phase * 3.0)
					col = col.lerp(furnace_glow, glow_k * glow_k * 0.56 * flicker)
				col.a = 1.0
				_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, t * 0.74, _smoothstep(0.25, 0.92, t), alpha), col)
		else:
			# Sunken island embers: BotW campfire soot-to-cream airy column.
			var cycle_rate := 0.110 + minf(wind_speed, 14.0) * 0.004
			var bend_max := 4.5 + wind_speed * 0.95
			for i in count:
				var p: Dictionary = puffs[i]
				var phase: float = p.phase
				var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.03, 1.0)
				var env := _smoothstep(0.0, 0.12, t) * (1.0 - _smoothstep(0.72, 1.0, t))
				var alpha := env * dist_fade * 0.58
				if alpha <= 0.003:
					_hide_instance_buf(buf, base_idx + i, phase)
					continue

				var curl := _curl_drift(_time * 1.2, phase, float(p.freq), 0.3 + t * 2.2, wind_xz, wind_perp)
				var bend := pow(t, 1.45) * bend_max
				var pos := origin + Vector3(0.0, 0.7 + t * 34.0, 0.0) + wind_xz * bend + curl
				var sc := lerpf(3.6, 12.5, pow(t, 0.88)) * float(p.scale_mul)
				var col := ember_soot.lerp(ember_cream, _smoothstep(0.12, 0.48, t))
				if t < 0.24:
					col = col.lerp(ember_warm, (1.0 - t / 0.24) * 0.42)
				col.a = 1.0
				_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, t * 0.78, _smoothstep(0.18, 0.82, t), alpha), col)
	return changed


func _update_mist_pool(s: AtmosphereState, wind_xz: Vector3, wind_perp: Vector3,
		wind_speed: float, sky_lit: Color, sky_base: Color, fog_tint: Color, daylight: float, sun_white: float,
		frustum: Array[Plane]) -> bool:
	var buf := _mist_buf
	var changed := false
	var frost_col := Color(0.68, 0.92, 1.0).lerp(sky_lit, 0.20) * lerpf(0.32, 1.02, sun_white)
	var halo_col := sky_lit.lerp(Color.WHITE, 0.28 * sun_white) * lerpf(0.32, 1.02, sun_white)
	var surf_col := Color(0.86, 0.94, 1.0).lerp(fog_tint, 0.30) * lerpf(0.24, 1.04, clampf(daylight, 0.0, 1.0))
	var canyon_col := fog_tint.lerp(sky_base, 0.30)

	for anchor: Dictionary in _mist_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos
		var kind: int = anchor.kind
		var aabb: AABB = anchor.aabb

		var visible := not bool(anchor.dead)
		var dist_fade := 0.0
		if visible:
			dist_fade = _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
			visible = dist_fade > 0.004
		# Anchor-specific fast rejects, then the frustum test.
		var flood_fade := 1.0
		if visible:
			match kind:
				MistKind.CRYO:
					if not frustum.is_empty() and not _in_frustum(frustum, aabb.get_center(), aabb.size.length() * 0.5 + 42.0):
						visible = false
				MistKind.FLOATING:
					flood_fade = 1.0 - _smoothstep(aabb.end.y - 6.0, aabb.end.y + 4.0, s.flood_level)
					if flood_fade <= 0.004:
						visible = false
					elif not frustum.is_empty() and not _in_frustum(frustum, origin, float(anchor.radius) * 1.2 + 50.0):
						visible = false
				MistKind.SURF:
					var crest_y := aabb.end.y - 2.0
					flood_fade = 1.0 - _smoothstep(crest_y - 4.0, crest_y, s.flood_level)
					if flood_fade <= 0.004:
						visible = false
					elif not frustum.is_empty() and not _in_frustum(frustum, origin, float(anchor.radius) + 20.0):
						visible = false
				MistKind.RUIN:
					var band_lo := aabb.position.y + aabb.size.y * 0.35
					flood_fade = 1.0 - _smoothstep(band_lo, aabb.position.y + aabb.size.y * 0.72, s.flood_level)
					if flood_fade <= 0.004:
						visible = false
					elif not frustum.is_empty() and not _in_frustum(frustum, origin, float(anchor.radius) + 24.0):
						visible = false
		if not visible:
			if bool(anchor.get("shown", true)):
				_hide_anchor_buf(buf, base_idx, puffs)
				anchor["shown"] = false
				changed = true
			continue
		anchor["shown"] = true
		changed = true

		match kind:
			MistKind.CRYO:
				# Cascading pale-glacial frost vapor pouring continuously off both seawall faces to waterline.
				var water_y := maxf(s.flood_level, 0.0) + 1.2
				var cycle_rate := 0.125
				var wall_n := Vector3.RIGHT if aabb.size.x <= aabb.size.z else Vector3.BACK
				var wall_t := Vector3.BACK if aabb.size.x <= aabb.size.z else Vector3.RIGHT
				var half_thick := (aabb.size.x if aabb.size.x <= aabb.size.z else aabb.size.z) * 0.5
				var long_half := (aabb.size.z if aabb.size.x <= aabb.size.z else aabb.size.x) * 0.44
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var t := fposmod(_time * cycle_rate + float(p.slot) + float(p.jitter) * 0.025, 1.0)
					var env := _smoothstep(0.0, 0.10, t) * (1.0 - _smoothstep(0.76, 1.0, t))
					var alpha := env * dist_fade * 0.72
					if alpha <= 0.003:
						_hide_instance_buf(buf, base_idx + i, phase)
						continue

					var side := 1.0 if (i % 2 == 0) else -1.0
					var y := lerpf(origin.y + 1.8, water_y, pow(t, 0.80))
					var outward := half_thick + 2.8 + pow(t, 0.85) * 11.5 + float(p.rad_t) * 3.5
					var along := sin(float(p.angle) + _time * 0.06) * minf(lerpf(14.0, 26.0, t), maxf(long_half, 14.0))
					var drift := wind_xz * (pow(t, 1.35) * (3.5 + minf(wind_speed, 16.0) * 0.95))
					var curl := _curl_drift(_time * 0.75, phase, float(p.freq), 1.4 + t * 2.2, wind_xz, wind_perp)
					var pos := Vector3(origin.x, y, origin.z) + wall_n * (side * outward) + wall_t * along + drift + curl
					var sc := lerpf(13.0, 27.0, t) * float(p.scale_mul)
					var col := frost_col
					col.a = 1.0
					_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, t * 0.50, 0.65, alpha), col)

			MistKind.FLOATING:
				# Wide sunlit cloud/mist halo cradling the underside collar with wispy downwind tails.
				var radius: float = float(anchor.radius)
				var tail_len := 8.5 + minf(wind_speed, 18.0) * 1.45
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var ang := float(p.angle) + _time * (0.04 + float(p.freq) * 0.012)
					var ring := Vector3(cos(ang), 0.0, sin(ang)) * (radius * lerpf(0.72, 1.16, float(p.rad_t)))
					var downwind_bias := maxf(ring.normalized().dot(wind_xz), 0.0)
					var tail := wind_xz * (downwind_bias * tail_len * (0.45 + 0.55 * float(p.rad_t)))
					var curl := _curl_drift(_time * 0.45, phase, float(p.freq), 2.4, wind_xz, wind_perp)
					var bob := (float(p.rad_t) - 0.5) * 4.2
					var pos := origin + ring + tail + curl + Vector3(0.0, bob, 0.0)
					var sc := lerpf(20.0, 38.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * lerpf(0.36, 0.44, 1.0 - downwind_bias * 0.28)
					if alpha <= 0.003:
						_hide_instance_buf(buf, base_idx + i, phase)
						continue
					var col := halo_col
					col.a = 1.0
					_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, 0.10 + downwind_bias * 0.22, 0.72, alpha), col)

			MistKind.SURF:
				# Continuous low coastal surf mist ringing the waterline; fades cleanly when island crest drowns.
				var water_y := maxf(s.flood_level, 1.0) + 1.5
				var radius: float = float(anchor.radius)
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var ang := float(p.angle) + _time * 0.048
					var breathe := 1.0 + 0.07 * sin(_time * 0.5 + phase)
					var ring := Vector3(cos(ang), 0.0, sin(ang)) * (radius * breathe)
					var drift := wind_xz * (minf(wind_speed, 12.0) * 0.22)
					var curl := _curl_drift(_time * 0.55, phase, float(p.freq), 1.3, wind_xz, wind_perp)
					var pos := Vector3(origin.x, water_y, origin.z) + ring + drift + Vector3(curl.x, curl.y * 0.35, curl.z)
					var sc := lerpf(10.0, 18.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * (0.32 + 0.06 * sin(_time * 0.45 + phase * 1.7))
					if alpha <= 0.003:
						_hide_instance_buf(buf, base_idx + i, phase)
						continue
					var col := surf_col
					col.a = 1.0
					_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, 0.14, 0.5, alpha), col)

			MistKind.RUIN:
				# Broad diffuse urban canyon haze nestled at 0.35..0.60 of cluster height; fades as Day-3 flood rises.
				var band_lo := aabb.position.y + aabb.size.y * 0.35
				var band_hi := aabb.position.y + aabb.size.y * 0.60
				var radius: float = float(anchor.radius)
				for i in count:
					var p: Dictionary = puffs[i]
					var phase: float = p.phase
					var ang := float(p.angle) + _time * 0.015
					var offset_xz := Vector3(cos(ang), 0.0, sin(ang)) * (radius * float(p.rad_t))
					var curl := _curl_drift(_time * 0.22, phase, float(p.freq), 4.8, wind_xz, wind_perp)
					var y := lerpf(band_lo, band_hi, float(p.height_t))
					var pos := Vector3(origin.x, y, origin.z) + offset_xz + curl
					var sc := lerpf(20.0, 38.0, float(p.scale_t)) * float(p.scale_mul)
					var alpha := dist_fade * flood_fade * 0.38
					if alpha <= 0.003:
						_hide_instance_buf(buf, base_idx + i, phase)
						continue
					var col := canyon_col
					col.a = 1.0
					_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, 0.14, 0.60, alpha), col)
	return changed


func _update_storm_pool(s: AtmosphereState, wind_xz: Vector3, wind_perp: Vector3, wind_speed: float,
		frustum: Array[Plane]) -> bool:
	var buf := _storm_buf
	var changed := false
	for anchor: Dictionary in _storm_anchors:
		var base_idx: int = anchor.offset
		var count: int = anchor.count
		var puffs: Array = anchor.puffs
		var origin: Vector3 = anchor.pos

		var visible := not bool(anchor.dead)
		var dist_fade := 0.0
		if visible:
			dist_fade = _range_fade(s.cam_pos.distance_to(origin), float(anchor.range))
			visible = dist_fade > 0.004
		if visible and not frustum.is_empty():
			visible = _in_frustum(frustum, origin + Vector3(0.0, 4.0, 0.0), 68.0)
		if not visible:
			if bool(anchor.get("shown", true)):
				_hide_anchor_buf(buf, base_idx, puffs)
				anchor["shown"] = false
				changed = true
			continue
		anchor["shown"] = true
		changed = true

		var swirl_speed := 0.20 + minf(wind_speed, 20.0) * 0.011
		var lean := wind_xz * minf(wind_speed * 0.55, 10.0)
		for i in count:
			var p: Dictionary = puffs[i]
			var phase: float = p.phase
			var ang := float(p.angle) + _time * swirl_speed * (0.78 + float(p.freq) * 0.35)
			var h_t: float = float(p.height_t)
			var y_off := lerpf(-14.0, 21.0, h_t)
			var ring_r := lerpf(2.5, 23.0, float(p.rad_t)) * (1.0 - absf(h_t - 0.45) * 0.35)
			var curl := _curl_drift(_time * 0.6, phase, float(p.freq), 2.6, wind_xz, wind_perp)
			var pos := origin + Vector3(cos(ang) * ring_r, y_off, sin(ang) * ring_r) + lean * h_t + curl
			var sc := lerpf(32.0, 52.0, float(p.scale_t)) * float(p.scale_mul)
			var alpha := dist_fade * lerpf(0.62, 0.72, 1.0 - h_t * 0.22)
			_set_instance_buf(buf, base_idx + i, pos, sc, Color(phase, 0.12 + 0.14 * sin(_time * 0.3 + phase), 0.35, alpha), Color.WHITE)
	return changed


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


func _make_mist_mat(noise_tex: Texture2D, detail_tex: Texture2D, scroll_a: Vector2, scroll_b: Vector2,
		opacity: float, erode_amount: float, erode_strength: float, erode_softness: float,
		rim_strength: float, spin_speed: float, warp_strength: float, soft_fade: float, priority: int,
		fog_strength := 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = priority
	mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	mat.set_shader_parameter(&"envelope_power", 1.40)
	mat.set_shader_parameter(&"noise_tex", noise_tex)
	mat.set_shader_parameter(&"detail_tex", detail_tex)
	mat.set_shader_parameter(&"curl_tex", TEX_CURL)
	mat.set_shader_parameter(&"base_color", Color(0.80, 0.83, 0.88))
	mat.set_shader_parameter(&"lit_color", Color(0.98, 0.97, 0.93))
	mat.set_shader_parameter(&"rim_color", Color(1.0, 0.95, 0.86))
	mat.set_shader_parameter(&"rim_strength", rim_strength)
	mat.set_shader_parameter(&"sun_lit_weight", 0.62)
	mat.set_shader_parameter(&"backscatter_strength", 0.22)
	mat.set_shader_parameter(&"opacity", opacity)
	mat.set_shader_parameter(&"emissive_gain", 1.0)
	mat.set_shader_parameter(&"fog_strength", fog_strength)
	mat.set_shader_parameter(&"use_instance_custom", 1.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"noise_scale", 1.50)
	mat.set_shader_parameter(&"scroll_speed", scroll_a)
	mat.set_shader_parameter(&"noise_influence", 0.85)
	mat.set_shader_parameter(&"detail_scale", 1.15)
	mat.set_shader_parameter(&"detail_scroll", scroll_b)
	mat.set_shader_parameter(&"detail_influence", 0.62)
	mat.set_shader_parameter(&"curl_scale", 1.10)
	mat.set_shader_parameter(&"curl_scroll", Vector2(0.015, -0.035))
	mat.set_shader_parameter(&"warp_strength", maxf(warp_strength, 0.10))
	mat.set_shader_parameter(&"erode_amount", erode_amount)
	mat.set_shader_parameter(&"erode_strength", erode_strength)
	mat.set_shader_parameter(&"erode_softness", erode_softness)
	mat.set_shader_parameter(&"spin_speed", spin_speed)
	mat.set_shader_parameter(&"rotate_by_phase", 1.0)
	mat.set_shader_parameter(&"soft_fade_dist", soft_fade)
	mat.set_shader_parameter(&"near_fade_start", 1.8)
	mat.set_shader_parameter(&"near_fade_end", 5.5)
	mat.set_shader_parameter(&"water_fade_dist", 0.65)
	return mat


static func _curl_drift(t_time: float, phase: float, freq: float, amp: float,
		wind_xz: Vector3, wind_perp: Vector3) -> Vector3:
	var w1 := t_time * (0.42 + freq * 0.22) + phase
	var w2 := t_time * (0.95 + freq * 0.41) + phase * 1.73
	var lat := (sin(w1) * 0.68 + cos(w2) * 0.32) * amp
	var up := (cos(w1 * 0.82 + 0.7) * 0.65 + sin(w2 * 1.15) * 0.35) * (amp * 0.34)
	var fwd := (sin(w1 * 0.64 + 1.9) * 0.65 + cos(w2 * 0.88 + 0.5) * 0.35) * (amp * 0.48)
	return wind_perp * lat + Vector3.UP * up + wind_xz * fwd


func _make_multimesh(count: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	return mm


## One 20-float slot per instance (12 transform, 4 color, 4 custom), hidden by a zero transform.
static func _make_buffer(count: int) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(count * 20)
	for i in count:
		var b := i * 20
		buf[b + 12] = 1.0
		buf[b + 13] = 1.0
		buf[b + 14] = 1.0
		buf[b + 15] = 1.0
		buf[b + 16] = 0.1
		buf[b + 17] = 1.0
	return buf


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


static func _set_instance_buf(buf: PackedFloat32Array, idx: int, pos: Vector3, scale_val: float,
		custom: Color, col: Color) -> void:
	var b := idx * 20
	buf[b] = scale_val
	buf[b + 1] = 0.0
	buf[b + 2] = 0.0
	buf[b + 3] = pos.x
	buf[b + 4] = 0.0
	buf[b + 5] = scale_val
	buf[b + 6] = 0.0
	buf[b + 7] = pos.y
	buf[b + 8] = 0.0
	buf[b + 9] = 0.0
	buf[b + 10] = 1.0
	buf[b + 11] = pos.z
	buf[b + 12] = col.r
	buf[b + 13] = col.g
	buf[b + 14] = col.b
	buf[b + 15] = col.a
	buf[b + 16] = custom.r
	buf[b + 17] = custom.g
	buf[b + 18] = custom.b
	buf[b + 19] = custom.a


static func _hide_instance_buf(buf: PackedFloat32Array, idx: int, phase: float) -> void:
	var b := idx * 20
	for k in 11:
		buf[b + k] = 0.0
	buf[b + 11] = 0.0 # column-major rows: zero scale, zero origin
	buf[b + 16] = maxf(phase, 0.01)
	buf[b + 17] = 1.0
	buf[b + 18] = 0.0
	buf[b + 19] = 0.0


static func _hide_anchor_buf(buf: PackedFloat32Array, base_idx: int, puffs: Array) -> void:
	for i in puffs.size():
		var p: Dictionary = puffs[i]
		_hide_instance_buf(buf, base_idx + i, float(p.phase))


static func _in_frustum(frustum: Array[Plane], center: Vector3, radius: float) -> bool:
	for pl: Plane in frustum:
		if pl.distance_to(center) > radius:
			return false
	return true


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
