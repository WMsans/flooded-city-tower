# tests/run.sh erosion
# Night-water hull erosion, ramp curve, storm chop, static terrain immunity, and Sea-Ice exclusion.
extends TestLib

const DT := 1.0 / 60.0
const NIGHT_STEP := 0.25 ## simulated seconds per clock.step_time call
const GONE_VOL := 0.5

var c: CityWorld
var clock: RunClock


func _clear_bodies() -> void:
	for b in c.bodies.all():
		b.queue_free()
	await step(4)
	await settle(c.world)


## Builds a block of `material` clear above the foundation, tears it cleanly, clears leftovers, and drops it at `at`.
func _make_raft(material: int, half: Vector3, at: Vector3) -> RigidBody3D:
	var spot := Vector3(0.0, 12.0 + half.y, 0.0)
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), material, true)
	await settle(c.world)
	var b := c.bodies.tear_box(Transform3D(Basis(), spot), half, 250)
	c.world.dig_box(Transform3D(Basis(), spot), half + Vector3(0.8, 0.8, 0.8), 250, true)
	await settle(c.world)
	b.global_transform = Transform3D(Basis(), at)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	return b


## Builds a two-layer raft (`bottom_mat` below `top_mat`) and drops it level at `at`.
func _make_layered_raft(bottom_mat: int, bottom_h: float, top_mat: int, top_h: float, half_xz: float, at: Vector3) -> RigidBody3D:
	var total_h := bottom_h + top_h
	var base_y := 12.0
	var b_center := Vector3(0.0, base_y + bottom_h * 0.5 - 0.25, 0.0)
	var t_center := Vector3(0.0, base_y + bottom_h + top_h * 0.5 + 0.25, 0.0)
	c.world.build_box(Transform3D(Basis(), b_center), Vector3(half_xz + 0.5, bottom_h * 0.5 + 0.25, half_xz + 0.5), bottom_mat, true)
	c.world.build_box(Transform3D(Basis(), t_center), Vector3(half_xz + 0.5, top_h * 0.5 + 0.25, half_xz + 0.5), top_mat, true)
	await settle(c.world)
	var tear_center := Vector3(0.0, base_y + total_h * 0.5, 0.0)
	var b := c.bodies.tear_box(Transform3D(Basis(), tear_center), Vector3(half_xz, total_h * 0.5, half_xz), 250)
	c.world.dig_box(Transform3D(Basis(), tear_center), Vector3(half_xz + 0.8, total_h * 0.5 + 0.8, half_xz + 0.8), 250, true)
	await settle(c.world)
	b.global_transform = Transform3D(Basis(), at)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.axis_lock_angular_x = true
	b.axis_lock_angular_z = true
	return b


func _is_gone(b: Variant) -> bool:
	if not is_instance_valid(b) or (b as Node).is_queued_for_deletion():
		return true
	var f := c.bodies.fragment_of(b)
	return f == null or f.get_volume() < GONE_VOL


func _vol_of(b: Variant) -> float:
	if not is_instance_valid(b) or (b as Node).is_queued_for_deletion():
		return 0.0
	var f := c.bodies.fragment_of(b)
	return f.get_volume() if f else 0.0


func _foam_wall_volume(center: Vector3, half: Vector3) -> float:
	var step_m := 0.5
	var solid := 0
	var x := -half.x + step_m * 0.5
	while x < half.x:
		var y := -half.y + step_m * 0.5
		while y < half.y:
			var z := -half.z + step_m * 0.5
			while z < half.z:
				if c.world.get_density(center + Vector3(x, y, z)) >= 0.5:
					solid += 1
				z += step_m
			y += step_m
		x += step_m
	return float(solid) * step_m * step_m * step_m


func _run() -> void:
	c = await city()
	clock = RunClock.new()
	clock.flood = c.flood
	clock.running = false
	_root.add_child(clock)
	c.flood.level = 0.0
	clock.set_phase_progress(RunClock.NIGHT, 0.0, true)
	c.flood.harmful = false

	print("ramp")
	check(Erosion.ramp(0.0) == 1.0 and Erosion.ramp(0.375) == 2.5 and Erosion.ramp(0.75) == 4.0 and Erosion.ramp(1.0) == 4.0, "ramp")

	print("safe water (harmful = false) and Sea-Ice exclusion")
	c.flood.harmful = false
	var safe_foam := await _make_raft(Mat.FOAM, Vector3(1.5, 0.5, 1.5), Vector3(20.0, 0.6, 0.0))
	await step(180)
	var safe_vol0 := _vol_of(safe_foam)
	await step(1800) # 30 s
	check(is_instance_valid(safe_foam) and absf(_vol_of(safe_foam) - safe_vol0) < 0.1,
		"harmful = false: 3x3x1 foam slab intact after 30 s (%.2f -> %.2f)" % [safe_vol0, _vol_of(safe_foam)])
	await _clear_bodies()

	print("nightfall erosion (progress = 0): 3x3x1 foam, 3x3x1 timber, static wall, ice, chop")
	c.flood.harmful = false
	var wall_center := Vector3(10.0, -1.5, 0.0)
	var wall_half := Vector3(0.75, 1.5, 2.0)
	c.world.build_box(Transform3D(Basis(), wall_center), wall_half, Mat.FOAM, true)
	await settle(c.world)
	var wall_vol0 := _foam_wall_volume(wall_center, wall_half)

	var foam_slab := await _make_raft(Mat.FOAM, Vector3(1.5, 0.5, 1.5), Vector3(22.0, 0.6, -8.0))
	var timber_slab := await _make_raft(Mat.TIMBER, Vector3(1.5, 0.5, 1.5), Vector3(22.0, 0.6, 8.0))
	var ice_slab := await _make_raft(Mat.ICE, Vector3(1.5, 0.5, 1.5), Vector3(34.0, 0.6, 0.0))
	# Mixed raft: submerged Ice base (2.5 m) held level under dry Foam deck (1.0 m) so Foam stays strictly above water.
	var dry_deck_raft := await _make_layered_raft(Mat.ICE, 2.5, Mat.FOAM, 1.0, 1.5, Vector3(34.0, -0.35, -12.0))
	dry_deck_raft.axis_lock_linear_y = true
	# Mixed raft: submerged Foam keel (1.0 m) under Ice block (2.0 m) -> power=1 Foam erosion must spare H2 Ice.
	var foam_ice_raft := await _make_layered_raft(Mat.FOAM, 1.0, Mat.ICE, 2.0, 1.5, Vector3(34.0, 0.0, 12.0))
	await step(240)
	var foam_v0 := _vol_of(foam_slab)
	var timber_v0 := _vol_of(timber_slab)
	var ice_v0 := _vol_of(ice_slab)
	var dry_deck_v0 := _vol_of(dry_deck_raft)
	var dry_deck_frag := c.bodies.fragment_of(dry_deck_raft)
	var dry_deck_foam0 := float(dry_deck_frag.get_materials().get(Mat.FOAM, 0.0)) if dry_deck_frag else 0.0
	var foam_ice_frag := c.bodies.fragment_of(foam_ice_raft)
	var foam_ice_ice0 := float(foam_ice_frag.get_materials().get(Mat.ICE, 0.0)) if foam_ice_frag else 0.0
	var foam_ice_foam0 := float(foam_ice_frag.get_materials().get(Mat.FOAM, 0.0)) if foam_ice_frag else 0.0
	clock.set_phase_progress(RunClock.NIGHT, 0.0, true)
	c.flood.harmful = true

	var foam_gone_t := -1.0
	var timber_gone_t := -1.0
	var wall_vol_30 := -1.0
	var ice_vol_30 := -1.0
	var dry_deck_vol_30 := -1.0
	var dry_deck_debt_30 := -1.0
	var foam_ice_ice_30 := -1.0
	var foam_ice_foam_30 := -1.0
	var max_tilt := 0.0
	var ticks := 95 * 60
	for i in ticks:
		await physics_frame
		var t := float(i + 1) * DT
		if is_instance_valid(timber_slab) and i < 30 * 60:
			max_tilt = maxf(max_tilt, timber_slab.global_basis.y.normalized().angle_to(Vector3.UP))
		if foam_gone_t < 0.0 and _is_gone(foam_slab):
			foam_gone_t = t
		if timber_gone_t < 0.0 and _is_gone(timber_slab):
			timber_gone_t = t
		if wall_vol_30 < 0.0 and i + 1 == 30 * 60:
			wall_vol_30 = _foam_wall_volume(wall_center, wall_half)
			ice_vol_30 = _vol_of(ice_slab)
			dry_deck_vol_30 = _vol_of(dry_deck_raft)
			dry_deck_debt_30 = float(c.erosion._debt.get(dry_deck_raft.get_instance_id(), 0.0)) if is_instance_valid(dry_deck_raft) else -1.0
			var fi_frag := c.bodies.fragment_of(foam_ice_raft) if is_instance_valid(foam_ice_raft) else null
			foam_ice_ice_30 = float(fi_frag.get_materials().get(Mat.ICE, 0.0)) if fi_frag else 0.0
			foam_ice_foam_30 = float(fi_frag.get_materials().get(Mat.FOAM, 0.0)) if fi_frag else 0.0
		if foam_gone_t >= 0.0 and timber_gone_t >= 0.0 and wall_vol_30 >= 0.0:
			break
	check(foam_gone_t >= 18.0 and foam_gone_t <= 32.0,
		"3x3x1 foam slab gone within 18..32 s (v0=%.2f, t=%.2f s, rem=%.2f)" % [foam_v0, foam_gone_t, _vol_of(foam_slab)])
	check(timber_gone_t >= 60.0 and timber_gone_t <= 90.0,
		"3x3x1 timber slab gone within 60..90 s (v0=%.2f, t=%.2f s, rem=%.2f)" % [timber_v0, timber_gone_t, _vol_of(timber_slab)])
	check(is_equal_approx(wall_vol_30, wall_vol0),
		"static foam wall under flood unchanged after 30 s (%.2f -> %.2f)" % [wall_vol0, wall_vol_30])
	check(is_instance_valid(ice_slab) and absf(ice_vol_30 - ice_v0) < 0.1,
		"pure sea-ice slab untouched by erosion after 30 s (%.2f -> %.2f)" % [ice_v0, ice_vol_30])
	check(is_instance_valid(dry_deck_raft) and dry_deck_foam0 > 1.0 and absf(dry_deck_vol_30 - dry_deck_v0) < 0.1 and is_zero_approx(dry_deck_debt_30),
		"mixed raft with dry foam deck over submerged ice accumulates no erosion (foam0=%.2f, vol %.2f -> %.2f, debt=%.3f, y=%.2f)" % [dry_deck_foam0, dry_deck_v0, dry_deck_vol_30, dry_deck_debt_30, dry_deck_raft.global_position.y if is_instance_valid(dry_deck_raft) else -999.0])
	check(foam_ice_foam0 > 1.0 and foam_ice_foam_30 < foam_ice_foam0 and absf(foam_ice_ice_30 - foam_ice_ice0) < 0.1,
		"mixed foam+ice raft erodes foam while sparing H2 ice (foam %.2f -> %.2f, ice %.2f -> %.2f)" % [foam_ice_foam0, foam_ice_foam_30, foam_ice_ice0, foam_ice_ice_30])
	check(max_tilt > 0.02, "storm chop rolls floating raft while harmful (max_tilt=%.3f rad)" % max_tilt)
	c.world.dig_box(Transform3D(Basis(), wall_center), wall_half + Vector3(0.5, 0.5, 0.5), 250, true)
	await _clear_bodies()

	print("full night (step_time 0 -> dawn): 120 m3 slabs and cubes")
	c.flood.harmful = false
	var foam_120_slab := await _make_raft(Mat.FOAM, Vector3(4.0, 1.5, 2.5), Vector3(24.0, 1.6, -12.0))
	var foam_120_cube := await _make_raft(Mat.FOAM, Vector3(2.466, 2.466, 2.466), Vector3(24.0, 2.6, 12.0))
	var timber_120_slab := await _make_raft(Mat.TIMBER, Vector3(4.0, 1.5, 2.5), Vector3(42.0, 1.6, -12.0))
	var timber_120_cube := await _make_raft(Mat.TIMBER, Vector3(2.466, 2.466, 2.466), Vector3(42.0, 2.6, 12.0))
	var rubber_120_cube := await _make_raft(Mat.RUBBER, Vector3(2.466, 2.466, 2.466), Vector3(60.0, 2.6, 0.0))
	await step(180) # let all 5 settle at their natural waterlines before nightfall
	for p_check: Vector3 in [Vector3(24, 0, -12), Vector3(24, 0, 12), Vector3(42, 0, -12), Vector3(42, 0, 12), Vector3(60, 0, 0)]:
		if c.generator.is_solid(p_check) or c.world.get_density(p_check) > 0.5:
			print("  WARN solid terrain at spawn %s!" % p_check)
	clock.set_phase_progress(RunClock.NIGHT, 0.0, true)
	c.flood.harmful = true

	var targets := {
		"foam_120_slab": [foam_120_slab, _vol_of(foam_120_slab), -1.0],
		"foam_120_cube": [foam_120_cube, _vol_of(foam_120_cube), -1.0],
		"timber_120_slab": [timber_120_slab, _vol_of(timber_120_slab), -1.0],
		"timber_120_cube": [timber_120_cube, _vol_of(timber_120_cube), -1.0],
		"rubber_120_cube": [rubber_120_cube, _vol_of(rubber_120_cube), -1.0],
	}

	var night_dur := float(clock.durations[RunClock.NIGHT])
	var steps_per_chunk := roundi(NIGHT_STEP / DT)
	var elapsed := 0.0
	while elapsed < night_dur and clock.phase == RunClock.NIGHT:
		await step(steps_per_chunk)
		elapsed += NIGHT_STEP
		clock.step_time(NIGHT_STEP, true)
		for k: String in targets:
			var rec: Array = targets[k]
			if float(rec[2]) < 0.0 and _is_gone(rec[0]):
				rec[2] = elapsed
		if c.bodies.all().is_empty():
			break
	await settle(c.world)
	for k: String in targets:
		var rec: Array = targets[k]
		var gone := _is_gone(rec[0])
		var pos_s := str((rec[0] as RigidBody3D).global_position) if is_instance_valid(rec[0]) else "freed"
		var debt_v := float(c.erosion._debt.get((rec[0] as RigidBody3D).get_instance_id(), 0.0)) if is_instance_valid(rec[0]) else 0.0
		check(gone, "%s gone before dawn (v0=%.2f, t=%.2f s, rem=%.2f, pos=%s, debt=%.2f)" % [k, float(rec[1]), float(rec[2]), _vol_of(rec[0]), pos_s, debt_v])
	check(c.bodies.all().is_empty(), "all split pieces also gone before dawn (left=%d, elapsed=%.2f s)" % [c.bodies.all().size(), elapsed])

	c.erosion.clear()
	c.flood.harmful = false
	await _clear_bodies()
