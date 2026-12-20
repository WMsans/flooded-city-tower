# tests/run.sh exposure
# Cold Snap and Heatwave exposure meters on a player in the real city: fill times by altitude, fire relief,
# heat build and drop, and the damage once full.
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
	check(is_equal_approx(float(consts.get("COLD_FILL", -1)), 20.0)
		and is_equal_approx(float(consts.get("COLD_SQUALL_FILL", -1)), 8.0)
		and is_equal_approx(float(consts.get("HEAT_FILL", -1)), 18.0)
		and is_equal_approx(float(consts.get("HEAT_FLARE_FILL", -1)), 8.0)
		and is_equal_approx(float(consts.get("DPS", -1)), 5.0)
		and is_equal_approx(float(consts.get("FIRE_REACH", -1)), 6.0)
		and is_equal_approx(float(consts.get("LINGER", -1)), 3.0)
		and is_equal_approx(float(consts.get("LINGER_MOVE", -1)), 2.0),
		"Exposure constants match the brief")
	probe.queue_free()
	await step(2)

	await _cold_waterline()
	await _cold_high()
	await _dusk_rate()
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
	var p := player(c, Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	var t0 := Time.get_ticks_msec()
	var full := await until(45.0, func() -> bool: return float(e.get("cold")) >= 1.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(full and absf(took - 36.0) <= 2.0, "cold fills in 36 ± 2 s at the waterline (%.1f s)" % took)

	p.health = Player.MAX_HEALTH
	var h0: float = p.health
	var t1 := Time.get_ticks_msec()
	await wait(2.0)
	var rate := (h0 - p.health) / ((Time.get_ticks_msec() - t1) / 1000.0)
	check(absf(rate - 2.75) <= 0.3, "once frozen at the waterline health drops 2.75 ± 0.3 HP/s (%.2f)" % rate)
	p.queue_free()
	await step(2)


func _cold_high() -> void:
	print("cold snap at +80 m")
	lull(&"cold")
	c.flood.level = PAD_Y - 80.0
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	var t0 := Time.get_ticks_msec()
	var full := await until(30.0, func() -> bool: return float(e.get("cold")) >= 1.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(full and absf(took - 20.0) <= 1.0, "cold fills in 20 ± 1 s at +80 m (%.1f s)" % took)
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
	var full := await until(28.0, func() -> bool: return float(e.get("heat")) >= 1.0)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(full and absf(took - 21.0) <= 2.0, "heat fills in 21 ± 2 s standing still at +80 m (%.1f s)" % took)

	var hud: CanvasLayer = load("res://game/ui/hud.tscn").instantiate()
	hud.player = p
	_root.add_child(hud)
	await step(2)
	check(is_equal_approx(hud.vignette.get_tint(&"heat"), float(e.get("heat")))
		and is_equal_approx(hud.vignette.get_tint(&"cold"), float(e.get("cold"))),
		"HUD vignette heat follows the meter (%.2f, %.2f)" % [hud.vignette.get_tint(&"heat"), e.get("heat")])
	hud.queue_free()
	await step(2)

	p.chem.wet = 1.0
	check(await until(2.0, func() -> bool: return float(e.get("heat")) < 0.8),
		"a wet body drops heat (%.2f)" % e.get("heat"))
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
	var full := await until(6.0, func() -> bool: return float(e.get("cold")) >= 0.1)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	var expect := 0.1 / (0.55 / 20.0)
	check(full and absf(took - expect) <= 0.5,
		"dusk fills at body_strength / COLD_FILL (%.2f s, expected %.2f s)" % [took, expect])
	p.queue_free()
	await step(2)


func _hot_fire() -> void:
	print("cold snap next to a hot, non-burning block")
	lull(&"cold")
	c.flood.level = PAD_Y - 0.1
	var hot_at := Vector3(-2.0, PAD_Y + 0.25, 0.0)
	c.world.build_box(Transform3D(Basis(), hot_at), Vector3(0.25, 0.25, 0.25), Mat.STEEL, true)
	await settle(c.world)
	c.world.add_element_sphere(hot_at, 0.6, {"temperature": 900.0}, 20.0, 10.0)
	check(await until(2.0, func() -> bool:
		return float(chem(hot_at).get("temperature", 0.0)) >= 250.0 and not bool(chem(hot_at).get("burning", false))),
		"the block 2 m away is hot but not burning")
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < 12.0:
		worst = maxf(worst, float(e.get("cold")))
		await physics_frame
	check(worst < 0.2, "a hot non-burning block 2 m away keeps cold below 0.2 (%.2f)" % worst)
	p.queue_free()
	await step(2)


func _hot_fire_beyond_reach() -> void:
	print("cold snap next to a hot block beyond reach")
	lull(&"cold")
	c.flood.level = PAD_Y - 0.1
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
	var filled := await until(6.0, func() -> bool: return float(e.get("cold")) >= 0.1)
	check(filled, "a hot block beyond 6 m does not clear cold (%.2f)" % e.get("cold"))
	p.queue_free()
	await step(2)


func _fire() -> void:
	print("cold snap next to a burning timber block")
	lull(&"cold")
	c.flood.level = PAD_Y - 0.1
	var block := Vector3(2.0, PAD_Y + 0.5, 0.0)
	c.world.build_box(Transform3D(Basis(), block), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
	await settle(c.world)
	var p := await fresh(Vector3(0, PAD_Y + 0.1, 0))
	var e := p.get_node(^"Exposure")
	e.set(&"cold", 0.0)
	c.world.add_element_sphere(block, 1.0, FIRE, 1.2, 10.0)
	check(await until(2.0, func() -> bool: return float(chem(block).get("temperature", 0.0)) >= 250.0 or bool(chem(block).get("burning", false))),
		"the timber block is burning")
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	var last := -1.0
	while (Time.get_ticks_msec() - t0) / 1000.0 < 60.0:
		var now := (Time.get_ticks_msec() - t0) / 1000.0
		if now - last >= 1.0:
			last = now
			if not bool(chem(block).get("burning", false)):
				c.world.build_box(Transform3D(Basis(), block), Vector3(0.5, 0.5, 0.5), Mat.TIMBER, true)
			c.world.add_element_sphere(block, 1.0, FIRE, 1.2, 10.0)
		worst = maxf(worst, float(e.get("cold")))
		await physics_frame
	check(worst < 0.2, "beside fire cold stays below 0.2 for 60 s (%.2f)" % worst)
	p.queue_free()
	await step(2)


func _shelter() -> void:
	print("cold snap leeward shelter")
	var t: Array[StringName] = [&"cold"]
	w.tonight = t
	w.heading = Vector3.RIGHT
	c.flood.level = PAD_Y - 0.1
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
	var want := float(Exposure.COLD_SQUALL_FILL) / float(Exposure.COLD_FILL)
	check(open_rate > 0.05, "cold fills an exposed player in the squall (%.3f/s)" % open_rate)
	check(absf(lee_rate / maxf(open_rate, 0.0001) - want) < 0.1,
		"leeward of a 4 m wall cold fills at the lull rate (%.3f/s against %.3f/s)" % [lee_rate, open_rate])
	lee.queue_free()
	open.queue_free()
	await step(2)
