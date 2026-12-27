# tests/run.sh exposure
# Compounding Cold Snap and Heatwave exposure meters on a player in the real city: fill times by altitude,
# fire relief, heat build and drop, and bidirectional compounding death with injury.
extends TestLib

const FIRE := {"temperature": 600.0, "fire_strength": 1.0}
const PAD_Y := 6.0 ## top of the concrete pad the players stand on

var c: CityWorld
var clock: RunClock
var w: Weather


## Forces `front` tonight in a lull, held still by the stopped clock.
func lull(front: StringName) -> void:
	var t: Array[StringName] = [front]
	w.tonight = t
	clock.set_phase_progress(RunClock.NIGHT, 5.0 / float(clock.durations[RunClock.NIGHT]), true)


func fresh(at: Vector3) -> Player:
	var p := player(c, at)
	await step(3)
	return p


func chem(at: Vector3) -> Dictionary:
	return c.world.get_chemistry(at)


func _run() -> void:
	c = await city()
	clock = RunClock.new()
	clock.flood = c.flood
	clock.night = 2
	_root.add_child(clock)
	w = Weather.new()
	w.city = c
	w.clock = clock
	_root.add_child(w)
	c.world.build_box(Transform3D(Basis(), Vector3(0, PAD_Y - 0.5, 0)), Vector3(8, 0.5, 8), Mat.CONCRETE, true)
	await settle(c.world)

	var probe := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e0 := probe.get_node_or_null(^"Exposure")
	check(e0 != null, "Player has an Exposure child")
	if e0 == null:
		return
	var consts: Dictionary = (e0.get_script() as Script).get_script_constant_map()
	check(is_equal_approx(float(consts.get("COLD_FILL", -1)), 35.0)
		and is_equal_approx(float(consts.get("COLD_SQUALL_FILL", -1)), 16.0)
		and is_equal_approx(float(consts.get("HEAT_FILL", -1)), 32.0)
		and is_equal_approx(float(consts.get("HEAT_FLARE_FILL", -1)), 16.0)
		and is_equal_approx(float(consts.get("FIRE_REACH", -1)), 6.0)
		and is_equal_approx(float(consts.get("LINGER", -1)), 3.0)
		and is_equal_approx(float(consts.get("LINGER_MOVE", -1)), 2.0)
		and not consts.has("DPS"),
		"Exposure constants match the brief (no DPS)")
	probe.queue_free()
	await step(2)

	await _cold_waterline()
	await _cold_high()
	await _cold_wet()
	await _dusk_rate()
	await _compounding_a()
	await _compounding_b()
	await _dawn_reset()
	await _heat_still()
	await _heat_walking()
	await _hot_fire_beyond_reach()
	await _hot_fire()
	await _fire()
	await _shelter()
	w.queue_free()


func _cold_waterline() -> void:
	print("cold snap at the waterline")
	lull(&"cold")
	c.flood.level = PAD_Y - 0.1 # the pad top is at the waterline
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	var t0 := Time.get_ticks_msec()
	await wait(4.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	var rate := float(e.get("cold")) / took
	check(absf(rate - 0.55 / 35.0) <= 0.003,
		"cold fills at 0.55 / 35.0 per second at the waterline (%.4f /s, want %.4f /s)" % [rate, 0.55 / 35.0])
	p.queue_free()
	await step(2)


func _cold_high() -> void:
	print("cold snap at +80 m")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	var deaths := [0]
	p.died.connect(func(_p: Player) -> void: deaths[0] += 1)
	e.set(&"cold", 0.0)
	var t0 := Time.get_ticks_msec()
	var reached := await until(10.0, func() -> bool: return float(e.get("cold")) >= 0.1)
	var first := (Time.get_ticks_msec() - t0) / 1000.0
	check(reached and absf(first - 3.5) <= 0.4,
		"cold reaches 0.1 in 3.5 ± 0.4 s at +80 m (%.1f s)" % first)
	var t1 := Time.get_ticks_msec()
	var full := await until(45.0, func() -> bool:
		return float(e.get("cold")) >= 1.0 or p.state == Player.DEAD)
	var total := first + (Time.get_ticks_msec() - t1) / 1000.0
	check(full and absf(total - 35.0) <= 1.5,
		"cold fills in 35 ± 1.5 s at +80 m when uninjured (%.1f s)" % total)
	check(p.state == Player.DEAD and deaths[0] == 1,
		"full cold kills without Injury and died fires once (state %d, died %d)" % [p.state, deaths[0]])
	check(is_equal_approx(p.health, Player.MAX_HEALTH) and is_zero_approx(p.injury()),
		"frost death leaves health at 100 and Injury at 0 (hp %.0f, injury %.0f)" % [p.health, p.injury()])
	check(is_zero_approx(p.effective_health()),
		"effective health is 0 at death (%.0f)" % p.effective_health())
	p.queue_free()
	await step(2)


func _cold_wet() -> void:
	print("cold snap wet body")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	p.chem.wet = 1.0
	var t0 := Time.get_ticks_msec()
	var reached := await until(10.0, func() -> bool: return float(e.get("cold")) >= 0.2)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(reached and absf(took - 3.5) <= 0.5,
		"a wet body fills cold 2x faster (0.2 in %.1f s, want 3.5 s)" % took)
	p.queue_free()
	await step(2)


func _dusk_rate() -> void:
	print("cold snap fill rate at dusk does not use Weather.ramp()")
	c.flood.level = PAD_Y - 0.1
	var t: Array[StringName] = [&"cold"]
	w.tonight = t
	clock.set_phase_progress(RunClock.DUSK, 0.5, true)
	check(clock.phase == RunClock.DUSK and is_equal_approx(w.ramp(), 0.5), "dusk weather ramp is 0.5")
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	var t0 := Time.get_ticks_msec()
	var full := await until(12.0, func() -> bool: return float(e.get("cold")) >= 0.1)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	var expect := 0.1 / (0.55 / 35.0)
	check(full and absf(took - expect) <= 0.5,
		"dusk fills at body_strength / COLD_FILL (%.2f s, expected %.2f s)" % [took, expect])
	p.queue_free()
	await step(2)


func _heat_still() -> void:
	print("heatwave standing still at +80 m")
	lull(&"heat")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"heat", 0.0)
	var t0 := Time.get_ticks_msec()
	var begun := await until(10.0, func() -> bool: return float(e.get("heat")) > 0.0)
	var delay := (Time.get_ticks_msec() - t0) / 1000.0
	check(begun and absf(delay - 3.0) <= 0.4,
		"heat begins after 3.0 ± 0.4 s linger at +80 m (%.2f s)" % delay)
	var t1 := Time.get_ticks_msec()
	var reached := await until(15.0, func() -> bool: return float(e.get("heat")) >= 0.2)
	var fill := (Time.get_ticks_msec() - t1) / 1000.0
	check(reached and absf(fill - 6.4) <= 0.5,
		"heat fills at 1.0 / 32.0 per second at +80 m (0.2 in %.1f s, want 6.4 s)" % fill)

	p.active = false
	var hud: CanvasLayer = load("res://game/ui/hud.tscn").instantiate()
	hud.player = p
	_root.add_child(hud)
	await step(2)
	check(is_equal_approx(hud.vignette.get_tint(&"heat"), float(e.get("heat")))
		and is_equal_approx(hud.vignette.get_tint(&"cold"), float(e.get("cold"))),
		"HUD vignette heat follows the meter (%.2f, %.2f)" % [hud.vignette.get_tint(&"heat"), e.get("heat")])
	hud.queue_free()
	await step(2)
	p.active = true

	e.set(&"heat", 0.8)
	p.chem.wet = 1.0
	var t2 := Time.get_ticks_msec()
	var cooled := await until(6.0, func() -> bool: return float(e.get("heat")) <= 0.0)
	var drop := (Time.get_ticks_msec() - t2) / 1000.0
	check(cooled and absf(drop - 3.2) <= 0.4,
		"a wet body drains heat via DRAIN_HEAT (0.8 in %.1f s, want 3.2 s)" % drop)
	p.queue_free()
	await step(2)


func _heat_walking() -> void:
	print("heatwave walking a loop")
	lull(&"heat")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(-5, PAD_Y + 0.1, -5))
	var e := p.get_node(^"Exposure")
	e.set(&"heat", 0.0)
	var loop: Array[Vector3] = [Vector3(5, PAD_Y, -5), Vector3(5, PAD_Y, 5), Vector3(-5, PAD_Y, 5), Vector3(-5, PAD_Y, -5)]
	var i := 0
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < 12.0:
		var to: Vector3 = loop[i] - p.global_position
		to.y = 0.0
		if to.length() < 0.4:
			i = (i + 1) % loop.size()
		else:
			p.rotation.y = atan2(-to.x, -to.z)
			p.intent = {"move": Vector2(0, -1)}
		worst = maxf(worst, float(e.get("heat")))
		await physics_frame
	check(worst < 0.3, "walking a 10 m loop keeps heat below 0.3 (%.2f)" % worst)
	p.queue_free()
	await step(2)


func _hot_fire() -> void:
	print("cold snap next to a hot, non-burning block")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var hot_at := Vector3(-2.0, PAD_Y + 0.25, 0.0)
	c.world.build_box(Transform3D(Basis(), hot_at), Vector3(0.25, 0.25, 0.25), Mat.STEEL, true)
	await settle(c.world)
	c.world.add_element_sphere(hot_at, 0.6, {"temperature": 900.0}, 20.0, 10.0)
	check(await until(2.0, func() -> bool:
		return float(chem(hot_at).get("temperature", 0.0)) >= 250.0 and not bool(chem(hot_at).get("burning", false))),
		"the block 2 m away is hot but not burning")
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.5)
	var t0 := Time.get_ticks_msec()
	var cleared := await until(6.0, func() -> bool: return float(e.get("cold")) <= 0.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(cleared and absf(took - 1.5) <= 0.4,
		"a hot block within 6 m clears cold via DRAIN_COLD (0.5 in %.1f s, want 1.5 s)" % took)
	await wait(1.0)
	check(float(e.get("cold")) < 0.05, "cold stays cleared beside a hot block (%.2f)" % e.get("cold"))
	p.queue_free()
	await step(2)


func _hot_fire_beyond_reach() -> void:
	print("cold snap next to a hot block beyond reach")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var hot_at := Vector3(-6.35, PAD_Y + 0.25, 0.0)
	c.world.build_box(Transform3D(Basis(), hot_at), Vector3(0.25, 0.25, 0.25), Mat.STEEL, true)
	await settle(c.world)
	c.world.add_element_sphere(hot_at, 0.3, {"temperature": 900.0}, 20.0, 10.0)
	check(await until(2.0, func() -> bool:
		return float(chem(hot_at).get("temperature", 0.0)) >= 250.0 and not bool(chem(hot_at).get("burning", false))),
		"the block 6.3 m away is hot but not burning")
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	var filled := await until(10.0, func() -> bool: return float(e.get("cold")) >= 0.1)
	check(filled, "a hot block beyond 6 m does not clear cold (%.2f)" % e.get("cold"))
	p.queue_free()
	await step(2)


func _fire() -> void:
	print("cold snap next to a burning timber block")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var block := Vector3(2.0, PAD_Y + 0.5, 0.0)
	c.world.build_box(Transform3D(Basis(), block), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(c.world)
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	c.world.add_element_sphere(block, 1.0, FIRE, 1.2, 10.0)
	check(await until(2.0, func() -> bool: return float(chem(block).get("temperature", 0.0)) >= 250.0 or bool(chem(block).get("burning", false))),
		"the timber block is burning")
	e.set(&"cold", 0.5)
	var cleared := await until(6.0, func() -> bool: return float(e.get("cold")) <= 0.0)
	check(cleared, "a burning timber block within 6 m clears cold (%.2f)" % e.get("cold"))
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	var last := -1.0
	while (Time.get_ticks_msec() - t0) / 1000.0 < 5.0:
		var now := (Time.get_ticks_msec() - t0) / 1000.0
		if now - last >= 1.0:
			last = now
			if not bool(chem(block).get("burning", false)):
				c.world.build_box(Transform3D(Basis(), block), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
			c.world.add_element_sphere(block, 1.0, FIRE, 1.2, 10.0)
		worst = maxf(worst, float(e.get("cold")))
		await physics_frame
	check(worst < 0.05, "beside burning timber cold stays cleared (%.2f)" % worst)
	p.queue_free()
	await step(2)


func _shelter() -> void:
	print("cold snap leeward shelter")
	var t: Array[StringName] = [&"cold"]
	w.tonight = t
	w.heading = Vector3.RIGHT
	c.flood.level = PAD_Y - 80.0
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / float(clock.durations[RunClock.NIGHT]), true)
	const Y := 12.0
	c.world.build_box(Transform3D(Basis(), Vector3(30, Y - 0.5, 30)), Vector3(8, 0.5, 8), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(28.0, Y + 2.0, 30.0)), Vector3(0.5, 2.0, 1.5), Mat.CONCRETE, true)
	await settle(c.world)
	var lee := player(c, Vector3(30, Y + 0.1, 30.0))
	var open := player(c, Vector3(30, Y + 0.1, 22.0))
	await step(3)
	lee.get_node(^"Exposure").set(&"cold", 0.0)
	open.get_node(^"Exposure").set(&"cold", 0.0)
	var t0 := Time.get_ticks_msec()
	await wait(2.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	var lee_rate := float(lee.get_node(^"Exposure").get("cold")) / took
	var open_rate := float(open.get_node(^"Exposure").get("cold")) / took
	var want := 16.0 / 35.0
	check(open_rate > 0.04, "cold fills an exposed player in the squall (%.3f/s)" % open_rate)
	check(absf(lee_rate / maxf(open_rate, 0.0001) - want) < 0.1,
		"leeward of a 4 m wall cold fills at the lull rate (%.3f/s against %.3f/s)" % [lee_rate, open_rate])
	lee.queue_free()
	open.queue_free()
	await step(2)


func _compounding_a() -> void:
	print("compounding lethality: cold into injury")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	var deaths := [0]
	p.died.connect(func(_p: Player) -> void: deaths[0] += 1)
	e.set(&"cold", 0.0)
	e.set(&"heat", 0.0)
	p.hurt(60.0)
	check(is_equal_approx(p.health, 40.0) and is_equal_approx(p.injury(), 60.0),
		"hurt(60) leaves health 40 and Injury 60 (hp %.0f, injury %.0f)" % [p.health, p.injury()])
	var killed := await until(20.0, func() -> bool: return p.state == Player.DEAD)
	check(killed and float(e.get("cold")) >= 0.4,
		"cold reaching >= 0.40 kills the injured player (cold %.2f)" % e.get("cold"))
	check(deaths[0] == 1 and p.state == Player.DEAD and is_zero_approx(p.effective_health()),
		"died fires once and effective health is 0 (died %d, state %d, effective %.0f)" % [deaths[0], p.state, p.effective_health()])
	p.queue_free()
	await step(2)


func _compounding_b() -> void:
	print("compounding lethality: injury into frost")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	var deaths := [0]
	p.died.connect(func(_p: Player) -> void: deaths[0] += 1)
	e.set(&"cold", 0.5)
	e.set(&"heat", 0.0)
	p.hurt(50.0)
	check(deaths[0] == 1 and p.state == Player.DEAD and is_zero_approx(p.effective_health()),
		"hurt(50) at 0.50 cold kills immediately and died fires once (died %d, state %d, effective %.0f)" % [deaths[0], p.state, p.effective_health()])
	p.queue_free()
	await step(2)


func _dawn_reset() -> void:
	print("dawn reset clears injury and exposure")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	p.hurt(40.0)
	e.set(&"cold", 0.35)
	e.set(&"heat", 0.2)
	check(is_equal_approx(p.effective_health(), 5.0),
		"injury and exposure compound before Dawn (effective %.0f)" % p.effective_health())
	var signals := []
	p.health_changed.connect(func(h: float) -> void: signals.append(h))
	p.heal_full()
	check(is_equal_approx(p.health, 100.0) and is_zero_approx(float(e.get("cold")))
		and is_zero_approx(float(e.get("heat"))) and is_equal_approx(p.effective_health(), 100.0)
		and signals.has(100.0),
		"heal_full restores health and clears cold/heat (hp %.0f, cold %.2f, heat %.2f, effective %.0f)" % [p.health, e.get("cold"), e.get("heat"), p.effective_health()])
	p.queue_free()
	await step(2)
