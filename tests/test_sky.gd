# tests/run.sh sky
# Day-night cycle: clock progress, moon rig, underwater fog preservation, cel params, and continuous sky arc.
extends TestLib


func _run() -> void:
	print("front sky")
	check(FrontSky.TINT.has(&"debris") and FrontSky.outline(&"debris").size() > 3, "storm debris has a jagged horizon outline")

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
		cel.set_look(3.0, 0.3, Color(0.5, 0.6, 0.9), Color(0.8, 0.9, 1.0))
		check(is_equal_approx(cel.lum_gain, 3.0) and is_equal_approx(cel.output_scale, 0.3)
			and cel.shadow_tint.is_equal_approx(Color(0.5, 0.6, 0.9))
			and cel.highlight_tint.is_equal_approx(Color(0.8, 0.9, 1.0)),
			"CelEffect.set_look updates day-night parameters atomically")
		cel.set_look(1.0, 1.0, Color.WHITE, Color.WHITE)
	var cel_src := FileAccess.get_file_as_string("res://game/look/cel/cel_outline.glsl")
	check(cel_src.contains("smoothstep(1.0, 1.6, lum)"),
		"cel_outline.glsl emissive pass-through starts strictly above diffuse 1.0")

	print("continuous day-night sky cycle")
	var run_clock := RunClock.new()
	run_clock.flood = c.flood
	run_clock.durations = {RunClock.DAY: 300.0, RunClock.DUSK: 60.0, RunClock.NIGHT: 180.0}
	_root.add_child(run_clock)
	var sky: Node = load("res://game/look/sky.gd").new()
	sky.city = c
	sky.clock = run_clock
	_root.add_child(sky)
	await step(2)

	# 1. Initial morning state on _ready() before clock.start()
	check(c.sun.global_basis.z.x > 0.5 and c.sun.global_basis.z.y > 0.15,
		"initial _ready() places Sun in eastern morning sky (%s)" % c.sun.global_basis.z)
	check(c.sun.shadow_enabled and not c.moon.shadow_enabled and is_equal_approx(c.moon.light_energy, 0.0),
		"initial _ready() has Sun shadowing and Moon off")

	# 2. Sun arc across DAY
	sky.apply_cycle(RunClock.DAY, 0.0)
	check(c.sun.global_basis.z.x > 0.5, "DAY 0.0: Sun in east (%s)" % c.sun.global_basis.z)
	sky.apply_cycle(RunClock.DAY, 0.5)
	var noon_water_sky: Color = c.flood.material.get_shader_parameter(&"sky_color")
	var noon_water_hor: Color = c.flood.material.get_shader_parameter(&"sky_horizon_color")
	check(c.sun.global_basis.z.y > 0.8 and absf(c.sun.global_basis.z.x) < 0.1 and c.sun.global_basis.z.z > 0.25,
		"DAY 0.5: Sun peaks high in tilted south sky (%s)" % c.sun.global_basis.z)
	sky.apply_cycle(RunClock.DAY, 1.0)
	check(c.sun.global_basis.z.x < -0.5, "DAY 1.0: Sun in west (%s)" % c.sun.global_basis.z)

	# 3. Dense sweep invariants (no underground light, single shadow caster, pop-free handoff)
	var samples: Array = []
	for p in [RunClock.DAY, RunClock.DUSK, RunClock.NIGHT]:
		for i in 40:
			samples.append([p, float(i) / 40.0])
	# Extra fine sampling across dusk twilight and pre-dawn crossings
	for i in 21:
		samples.append([RunClock.DUSK, 0.45 + 0.005 * float(i)])
		samples.append([RunClock.NIGHT, 0.88 + 0.004 * float(i)])
	samples.append([RunClock.DAWN, 1.0])
	var underground_bad := 0
	var double_shadow_bad := 0
	var handoff_pop_bad := 0
	var prev_sun_shadow := true
	var prev_sun_energy := 0.0
	var prev_moon_energy := 0.0
	var first_sample := true
	for s in samples:
		sky.apply_cycle(s[0], s[1])
		if c.sun.global_basis.z.y <= 0.0 and c.sun.light_energy > 0.0:
			underground_bad += 1
		if c.moon.global_basis.z.y <= 0.0 and c.moon.light_energy > 0.0:
			underground_bad += 1
		if c.sun.shadow_enabled and c.moon.shadow_enabled:
			double_shadow_bad += 1
		if not first_sample and s[0] != RunClock.DAWN and c.sun.shadow_enabled != prev_sun_shadow:
			# Only check adjacent samples in continuous sweeps
			if c.sun.light_energy > 0.01 and c.moon.light_energy > 0.01:
				handoff_pop_bad += 1
		prev_sun_shadow = c.sun.shadow_enabled
		prev_sun_energy = c.sun.light_energy
		prev_moon_energy = c.moon.light_energy
		first_sample = false
	# Explicit pop-free check right at both horizon crossings
	sky.apply_cycle(RunClock.DUSK, 0.5)
	if c.sun.light_energy > 0.01 or c.moon.light_energy > 0.01:
		handoff_pop_bad += 1
	sky.apply_cycle(RunClock.NIGHT, 165.0 / 180.0) # sun_angle = 360 deg, moon_angle = 180 deg
	if c.sun.light_energy > 0.01 or c.moon.light_energy > 0.01:
		handoff_pop_bad += 1
	check(underground_bad == 0, "neither Sun nor Moon ever lights from below horizon (%d violations)" % underground_bad)
	check(double_shadow_bad == 0, "never two active shadow casters (%d violations)" % double_shadow_bad)
	check(handoff_pop_bad == 0, "twilight/pre-dawn shadow handoffs happen at zero energy (%d violations)" % handoff_pop_bad)

	# 4. Moonlit Night
	sky.apply_cycle(RunClock.NIGHT, 0.5)
	var night_fog := c.environment.fog_light_color
	var night_water_sky: Color = c.flood.material.get_shader_parameter(&"sky_color")
	var night_water_hor: Color = c.flood.material.get_shader_parameter(&"sky_horizon_color")
	check(c.moon.global_basis.z.y > 0.8 and c.moon.shadow_enabled and c.moon.light_energy >= 0.3 and is_equal_approx(c.sun.light_energy, 0.0),
		"NIGHT 0.5: Moon high overhead casting shadows (dir=%s e=%.2f sun_e=%.2f)" % [c.moon.global_basis.z, c.moon.light_energy, c.sun.light_energy])
	if cel != null:
		check(cel.output_scale < 0.5 and cel.lum_gain > 1.5,
			"NIGHT 0.5: CelEffect darkens output and lifts exposure (gain=%.2f scale=%.2f)" % [cel.lum_gain, cel.output_scale])
	check(night_water_sky.get_luminance() < 0.35 and night_water_hor.get_luminance() < 0.35
		and night_water_sky.get_luminance() < noon_water_sky.get_luminance() * 0.5
		and night_water_hor.get_luminance() < noon_water_hor.get_luminance() * 0.5,
		"NIGHT 0.5: water sky reflections darken far below noon (sky=%.3f hor=%.3f)" % [night_water_sky.get_luminance(), night_water_hor.get_luminance()])

	# 5. Dawn
	sky.apply_cycle(RunClock.DAWN, 1.0)
	check(c.sun.global_basis.z.x > 0.5 and c.sun.global_basis.z.y > 0.15 and c.sun.shadow_enabled and is_equal_approx(c.moon.light_energy, 0.0),
		"DAWN: Sun back in eastern sky casting shadows, Moon off (%s)" % c.sun.global_basis.z)

	# 6. Underwater fog protection across phase transition
	sky.set_process(false)
	sky.apply_cycle(RunClock.DUSK, 0.5)
	cam.position = Vector3(0, c.flood.level - 3.0, 0)
	await step(3)
	check(c.underwater.is_underwater(), "submerged at DUSK")
	sky.apply_cycle(RunClock.NIGHT, 0.5)
	check(c.environment.fog_light_color.is_equal_approx(FloodUnderwater.FOG_COLOR),
		"advancing to NIGHT while underwater preserves underwater fog")
	cam.position = Vector3(0, 6.0, 0)
	await step(3)
	check(not c.underwater.is_underwater() and c.environment.fog_light_color.is_equal_approx(night_fog),
		"surfacing at NIGHT restores Night air fog color (%s vs %s)" % [c.environment.fog_light_color, night_fog])

	print("creative scrub does not corrupt run state or stack flood")
	var scrub_clock := RunClock.new()
	scrub_clock.flood = c.flood
	scrub_clock.durations = {RunClock.DAY: 100.0, RunClock.DUSK: 40.0, RunClock.NIGHT: 80.0}
	_root.add_child(scrub_clock)
	var rs := RunState.new()
	rs.clock = scrub_clock
	_root.add_child(rs)
	var phase_events: Array[int] = []
	scrub_clock.phase_changed.connect(func(p: int) -> void: phase_events.append(p))
	scrub_clock.start()
	var mode: CreativeMode = load("res://game/debug/creative.tscn").instantiate()
	_root.add_child(mode)
	await step(2)
	mode.clock = scrub_clock
	var flood0 := c.flood.level
	# Scrub forward across NIGHT and into DAWN, then back and across NIGHT again
	mode.step_time(160.0) # into NIGHT
	mode.step_time(100.0) # into DAWN
	mode.step_time(-150.0) # back to DAY/DUSK
	mode.step_time(100.0) # across NIGHT again
	await step(5)
	check(not rs.over, "creative scrub into DAWN does not end the run")
	check(phase_events.is_empty(), "creative scrub is silent and does not emit phase_changed (%s)" % [phase_events])
	check(is_equal_approx(c.flood.level, flood0), "creative scrub across NIGHT does not stack flood rises (%.2f vs %.2f)" % [c.flood.level, flood0])
	mode.queue_free()
	rs.queue_free()
	scrub_clock.queue_free()

	sky.queue_free()
	run_clock.queue_free()
	cam.queue_free()
	c.queue_free()
	await step(2)
