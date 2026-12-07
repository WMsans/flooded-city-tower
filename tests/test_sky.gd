# tests/run.sh sky
# Day-night cycle: clock progress, moon rig, underwater fog preservation, cel params, and continuous sky arc.
extends TestLib


func _run() -> void:
	print("clock progress")
	var clock := RunClock.new()
	clock.durations = {RunClock.DAY: 10.0, RunClock.DUSK: 4.0, RunClock.NIGHT: 8.0}
	_root.add_child(clock)
	check(is_equal_approx(clock.phase_progress(), 0.0), "before start, DAY progress is 0")
	clock.start()
	clock.set_phase_progress(RunClock.DAY, 0.25)
	check(clock.phase == RunClock.DAY and is_equal_approx(clock.left(), 7.5) and is_equal_approx(clock.phase_progress(), 0.25),
		"set_phase_progress sets left and progress (phase=%d left=%.2f p=%.2f)" % [clock.phase, clock.left(), clock.phase_progress()])
	clock.step_time(9.5) # 2.5 + 9.5 = 12.0 -> 2.0s into DUSK (0.5)
	check(clock.phase == RunClock.DUSK and is_equal_approx(clock.phase_progress(), 0.5),
		"step_time advances across phase boundary into DUSK 0.5 (phase=%d p=%.2f)" % [clock.phase, clock.phase_progress()])
	clock.step_time(-20.0)
	check(clock.phase == RunClock.DAY and is_equal_approx(clock.phase_progress(), 0.0),
		"step_time negative clamps at DAY 0.0 (phase=%d p=%.2f)" % [clock.phase, clock.phase_progress()])
	clock.step_time(100.0)
	check(clock.phase == RunClock.DAWN and is_equal_approx(clock.phase_progress(), 1.0),
		"step_time past end clamps at DAWN 1.0 (phase=%d p=%.2f)" % [clock.phase, clock.phase_progress()])
	clock.durations = {RunClock.DAY: 0.0, RunClock.DUSK: 0.0, RunClock.NIGHT: 0.0}
	clock.set_phase_progress(RunClock.DAY, 0.5)
	var zp := clock.phase_progress()
	check(not is_nan(zp) and is_equal_approx(zp, 1.0), "zero duration returns 1.0 without NaN (%.2f)" % zp)
	clock.queue_free()

	print("city moon & underwater fog")
	var c := await city()
	check(c.sun is DirectionalLight3D and c.moon is DirectionalLight3D, "CityWorld exposes Sun and Moon DirectionalLight3Ds")
	check(c.underwater is FloodUnderwater, "CityWorld exposes FloodUnderwater")
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6.0, 0)
	_root.add_child(cam)
	cam.current = true
	await step(3)
	var air_a := Color(0.2, 0.3, 0.4)
	c.underwater.set_air_fog_color(air_a)
	check(not c.underwater.is_underwater(), "above water initially")
	check(c.environment.fog_light_color.is_equal_approx(air_a), "set_air_fog_color updates fog above water")
	cam.position = Vector3(0, c.flood.level - 3.0, 0)
	await step(3)
	check(c.underwater.is_underwater(), "diving below flood activates underwater")
	check(c.environment.fog_light_color.is_equal_approx(FloodUnderwater.FOG_COLOR), "underwater fog color active while submerged")
	var air_b := Color(0.05, 0.06, 0.12)
	c.underwater.set_air_fog_color(air_b)
	check(c.environment.fog_light_color.is_equal_approx(FloodUnderwater.FOG_COLOR),
		"set_air_fog_color does not overwrite underwater fog while submerged")
	cam.position = Vector3(0, 6.0, 0)
	await step(3)
	check(not c.underwater.is_underwater(), "surfacing clears underwater")
	check(c.environment.fog_light_color.is_equal_approx(air_b),
		"surfacing restores the latest night air fog color (%s)" % c.environment.fog_light_color)

	print("cel effect parameters")
	var cel: CelEffect = null
	for fx in c.world_environment.compositor.compositor_effects:
		if fx is CelEffect:
			cel = fx
	check(cel != null, "CityWorld compositor has a CelEffect")
	if cel != null:
		check(is_equal_approx(cel.lum_gain, 1.0) and is_equal_approx(cel.output_scale, 1.0),
			"CelEffect defaults keep daytime gain/scale 1.0")
		check(cel.shadow_tint == Color.WHITE and cel.highlight_tint == Color.WHITE,
			"CelEffect defaults keep neutral white tints")
		cel.lum_gain = 3.0
		cel.output_scale = 0.3
		cel.shadow_tint = Color(0.5, 0.6, 0.9)
		cel.highlight_tint = Color(0.8, 0.9, 1.0)
		check(is_equal_approx(cel.lum_gain, 3.0) and is_equal_approx(cel.output_scale, 0.3)
			and cel.shadow_tint.is_equal_approx(Color(0.5, 0.6, 0.9))
			and cel.highlight_tint.is_equal_approx(Color(0.8, 0.9, 1.0)),
			"CelEffect day-night parameters update cleanly")
		cel.lum_gain = 1.0
		cel.output_scale = 1.0
		cel.shadow_tint = Color.WHITE
		cel.highlight_tint = Color.WHITE

	cam.queue_free()
	c.queue_free()
	await step(2)
