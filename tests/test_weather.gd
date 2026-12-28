# tests/run.sh weather
# Weather fronts: the seeded schedule, when a front shows and blows, strength by altitude, and each front's effect:
# rain on what the sky sees, lightning on steel, cold, heat, fog, wind and surge; and all of it put back at dawn.
extends TestLib

var c: CityWorld
var clock: RunClock
var w: Weather
var p: Player


## The night `fronts` blow at full strength, with the flood so far under `y` that they are at full strength there.
func night(fronts: Array, y: float) -> void:
	var t: Array[StringName] = []
	t.assign(fronts)
	w.tonight = t
	c.flood.level = y - Weather.ALTITUDE_FULL
	# 20 s into the night is always inside the first squall (lull 10..15 s, squall 15..20 s)
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / float(clock.durations[RunClock.NIGHT]), true)


func day() -> void:
	clock.set_phase_progress(RunClock.DAY, 0.0, true)
	await step(3)


func chem(at: Vector3) -> Dictionary:
	return c.world.get_chemistry(at)


## Whether the physics world has the terrain straight down onto `at`.
func far_collides(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 5.0, at + Vector3.DOWN)
	return not c.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func block(at: Vector3, material: int, half: Vector3) -> void:
	c.world.build_box(Transform3D(Basis(), at), half, material, true)


## Puts the shared player back on its feet at full health with exposure cleared for the next scenario.
func reset_player() -> void:
	if p.state == Player.DEAD:
		p.state = Player.WALK
	p.heal_full()


func _run() -> void:
	_schedule()
	c = await city()
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)
	await settle(c.world)
	clock = RunClock.new()
	clock.flood = c.flood
	clock.night = 2
	_root.add_child(clock)
	w = Weather.new()
	w.city = c
	w.clock = clock
	_root.add_child(w)
	_when()
	_curves()
	p = player(c, Vector3(0, 2.1, 0))
	await step(5)
	await _squalls()
	await _rain()
	await _thunder()
	await _cold()
	await _by_height()
	await _no_pull_back()
	await _heat_and_fog()
	await _wind()
	await _surge()
	await _surge_steam()
	_horizon()


func _schedule() -> void:
	print("schedule")
	var primaries := Weather.SHELTER + Weather.RELOCATE
	var bad := []
	var seen := {}
	var n5_pairs := 0
	for s in range(1, 501):
		var plan := Weather.schedule(s)
		if plan != Weather.schedule(s):
			bad.append([s, "not deterministic"])
		if plan.size() != RunClock.NIGHTS or not plan[0].is_empty():
			bad.append([s, "night 1", plan])
		var prev: Array = []
		for n in range(1, 5):
			var t: Array = plan[n]
			if n == 1 and (t.size() != 1 or not primaries.has(t[0])):
				bad.append([s, 2, "one primary", t])
			if n == 2 and (t.size() < 1 or t.size() > 2 or not primaries.has(t[0])
					or t.slice(1).any(func(f: StringName) -> bool: return not Weather.MODIFIERS.has(f))):
				bad.append([s, 3, "primary plus optional modifier", t])
			if n >= 3 and t.size() != 2:
				bad.append([s, n + 1, "two fronts", t])
			for f: StringName in t:
				seen[f] = true
				if not Weather.FRONTS.has(f) or t.count(f) > 1:
					bad.append([s, n + 1, "front", t])
			for i in t.size():
				for j in range(i + 1, t.size()):
					for pair: Array in Weather.CLASHES:
						if pair.has(t[i]) and pair.has(t[j]):
							bad.append([s, n + 1, "clash", t])
			var here := t.filter(func(f: StringName) -> bool: return primaries.has(f))
			for f: StringName in here:
				if prev.has(f):
					bad.append([s, n + 1, "repeat", t, prev])
			prev = here
			if n == 4 and t.any(func(f: StringName) -> bool: return Weather.SHELTER.has(f)) \
					and t.any(func(f: StringName) -> bool: return Weather.RELOCATE.has(f)):
				n5_pairs += 1
	check(bad.is_empty(), "5-night composition, clashes and no primary repeats (%s)" % [bad.slice(0, 3)])
	check(seen.size() == 8, "every one of the 8 fronts turns up (%d)" % seen.size())
	var share := float(n5_pairs) / 500.0
	check(share >= 0.6 and share <= 0.8, "night 5 shelter + relocate is about 70%% (%.2f)" % share)
	check(Weather.schedule(1) != Weather.schedule(2) or Weather.schedule(3) != Weather.schedule(4), "seeds differ")


func _when() -> void:
	print("when and how hard")
	var t: Array[StringName] = [&"rain"]
	w.tonight = t
	clock.set_phase_progress(RunClock.DAY, 0.49, true)
	check(not w.visible() and not w.active(), "nothing on the horizon before midday")
	clock.set_phase_progress(RunClock.DAY, 0.51, true)
	check(w.visible() and not w.active(), "seen from midday, not yet here")
	clock.set_phase_progress(RunClock.DUSK, 0.0, true)
	check(w.visible() and w.active(), "here at dusk")
	clock.set_phase_progress(RunClock.DAWN, 1.0, true)
	check(not w.visible() and not w.active(), "gone at dawn")
	check(w.strength_at(c.flood.level + 80.0) == 1.0 and w.strength_at(c.flood.level) == 0.1
		and is_equal_approx(w.strength_at(c.flood.level + 40.0), 0.5) and w.strength_at(c.flood.level + 500.0) == 1.0,
		"strength grows with height above the flood, 0.1 to 1")


func _curves() -> void:
	print("curves")
	c.flood.level = 4.0
	check(is_equal_approx(w.body_strength_at(c.flood.level), 0.55), "body strength is 0.55 at the waterline (%.2f)" % w.body_strength_at(c.flood.level))
	check(is_equal_approx(w.body_strength_at(c.flood.level + 80.0), 1.0), "and 1.0 at 80 m (%.2f)" % w.body_strength_at(c.flood.level + 80.0))
	clock.set_phase_progress(RunClock.DUSK, 0.0, true)
	var start: float = w.ramp()
	clock.set_phase_progress(RunClock.DUSK, 0.5, true)
	var half: float = w.ramp()
	clock.set_phase_progress(RunClock.NIGHT, 0.0, true)
	var night_ramp: float = w.ramp()
	check(is_zero_approx(start) and is_equal_approx(half, 0.5) and is_equal_approx(night_ramp, 1.0),
		"dusk ramps 0 to 1 and night stays full (%.2f, %.2f, %.2f)" % [start, half, night_ramp])


## The squall states over one night of `weather`, sampled every 10 ms.
func _sequence(weather: Weather) -> Array:
	var out := []
	var dur := float(clock.durations[RunClock.NIGHT])
	var last := &""
	var started := 0.0
	var t := 0.0
	while t <= dur + 0.0001:
		clock.set_phase_progress(RunClock.NIGHT, clampf(t / dur, 0.0, 1.0), true)
		var s: StringName = weather.squall()
		if s != last:
			if last != &"":
				out.append([last, t - started])
			last = s
			started = t
		t += 0.01
	if last != &"":
		out.append([last, dur - started])
	return out


## Whether any of the weather's streak particles is emitting.
func _streaking() -> bool:
	for n in w.get_children():
		if n is CPUParticles3D and (n as CPUParticles3D).emitting:
			return true
	return false


func _squalls() -> void:
	print("squalls and lulls")
	var t: Array[StringName] = [&"rain"]
	w.tonight = t
	var seq := _sequence(w)
	var bad := []
	var squalls := 0
	var lulls := 0
	var i := 0
	while i < seq.size():
		var state: StringName = seq[i][0]
		var length: float = seq[i][1]
		var last := i == seq.size() - 1
		if state == &"lull":
			lulls += 1
			var total := length
			var tele := -1.0
			var tele_last := false
			if i + 1 < seq.size() and seq[i + 1][0] == &"telegraph":
				tele = float(seq[i + 1][1])
				total += tele
				tele_last = i + 1 == seq.size() - 1
				last = tele_last
				i += 1
			if not last and (total < 10.0 - 0.05 or total > 15.0 + 0.05):
				bad.append(["lull", total])
			if tele >= 0.0 and not tele_last and absf(tele - 2.0) > 0.05:
				bad.append(["telegraph", tele])
		elif state == &"telegraph":
			if not last and absf(length - 2.0) > 0.05:
				bad.append(["telegraph", length])
		elif state == &"squall":
			squalls += 1
			if not last and (length < 15.0 - 0.05 or length > 20.0 + 0.05):
				bad.append(["squall", length])
			if i == 0 or seq[i - 1][0] != &"telegraph":
				bad.append(["no telegraph", i])
		i += 1
	check(bad.is_empty(), "squalls 15..20 s, lulls 10..15 s, 2 s telegraph before each squall (%s)" % [bad.slice(0, 3)])
	check(squalls >= 3 and lulls >= 3, "many squalls and lulls in a night (%d, %d)" % [squalls, lulls])

	var dur := float(clock.durations[RunClock.NIGHT])
	var gust_bad := []
	var step_s := 0.0
	while step_s < dur:
		clock.set_phase_progress(RunClock.NIGHT, step_s / dur, true)
		var s: StringName = w.squall()
		var want := 1.0 if s == &"squall" else 0.3
		if not is_equal_approx(w.gust(), want):
			gust_bad.append([s, w.gust()])
		step_s += 0.05
	check(gust_bad.is_empty(), "gust is 0.3 in lulls and telegraphs and 1.0 in squalls (%s)" % [gust_bad.slice(0, 3)])
	clock.set_phase_progress(RunClock.DAY, 0.5, true)
	check(is_zero_approx(w.gust()), "gust is 0 by day (%.2f)" % w.gust())

	var w2 := Weather.new()
	w2.city = c
	w2.clock = clock
	_root.add_child(w2)
	var seq2 := _sequence(w2)
	check(seq == seq2, "the same seed gives the same night's sequence")
	w2.free()

	var wind: Array[StringName] = [&"wind"]
	w.tonight = wind
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / dur, true)
	await step(2)
	check(_streaking(), "white streaks mark a wind squall round the player")
	var tele_t := 0.0
	var scan := 0.0
	while scan < dur:
		clock.set_phase_progress(RunClock.NIGHT, scan / dur, true)
		if w.squall() == &"telegraph":
			tele_t = scan
			break
		scan += 0.05
	clock.set_phase_progress(RunClock.NIGHT, tele_t / dur, true)
	await step(2)
	check(_streaking(), "and telegraph a wind squall")
	clock.set_phase_progress(RunClock.NIGHT, 0.5 / dur, true)
	await step(2)
	check(not _streaking(), "no streaks in a wind lull")
	clock.set_phase_progress(RunClock.DAY, 0.5, true)
	await step(2)
	check(not _streaking(), "no streaks by day")


func _rain() -> void:
	print("rain")
	block(Vector3(0, 7, -4), Mat.CONCRETE, Vector3(3, 0.5, 3))
	block(Vector3(-4, 49, 4), Mat.CONCRETE, Vector3(3, 0.5, 3)) # 45 m from the viewer: past where terrain collides
	await settle(c.world)
	check(not far_collides(Vector3(-4, 49, 4)), "a roof 45 m up has no collision")
	night([&"rain"], 7.5)
	await wait(20.0)
	var roof := float(chem(Vector3(0, 7.25, -4)).wetness)
	var under := float(chem(Vector3(0, 1.75, -4)).wetness)
	check(roof > 0.3, "an open concrete roof gets wet (%.2f)" % roof)
	check(float(chem(Vector3(-4, 1.75, 4)).wetness) < 0.05, "nor does the ground under a roof 45 m up (%.2f)" % chem(Vector3(-4, 1.75, 4)).wetness)
	c.world.dig_box(Transform3D(Basis(), Vector3(-4, 49, 4)), Vector3(3.5, 1, 3.5), 250, true)
	check(under < 0.05, "the floor under it does not (%.2f)" % under)
	check(float(chem(Vector3(5, 1.75, 4)).wetness) > 0.3, "open ground does")
	await day()


func _thunder() -> void:
	print("thunder")
	c.world.dig_box(Transform3D(Basis(), Vector3(0, 7, -4)), Vector3(3.5, 1, 3.5), 250, true) # the rain roof
	check(is_equal_approx(Weather.STRIKE_TELEGRAPH, 2.0) and is_equal_approx(Weather.STRIKE_EVERY, 12.0)
		and is_equal_approx(Weather.BOLT, 55.0) and is_equal_approx(Weather.PULSE, 20.0)
		and is_equal_approx(Weather.CRATER, 2.0),
		"lightning: 2 s telegraph, 12 s interval, 55 bolt, 20 pulse, 2 m crater")
	var warned: Array[Vector3] = []
	w.strike_warned.connect(func(at: Vector3) -> void: warned.append(at))

	# steel post highest: warn for 2 s, then the post holds charge
	block(Vector3(5, 4, 4), Mat.STEEL, Vector3(0.5, 2, 0.5)) # top at y = 6
	await settle(c.world)
	night([&"thunder"], 2.0)
	p.global_position = Vector3(0, 2.1, 0)
	await step(2)
	warned.clear()
	w.strike()
	check(warned.size() == 1 and Vector2(warned[0].x - 5.0, warned[0].z - 4.0).length() < 1.5 and warned[0].y > 5.0,
		"strike warns at the highest steel post (%s)" % [warned])
	check(is_equal_approx(w._strike_in, 8.0), "squall strikes come every 8 s (%.1f)" % w._strike_in)
	await wait(1.9)
	check(float(chem(Vector3(5, 5.75, 4)).charge) < 0.1 and c.world.get_density(Vector3(5, 5.75, 4)) > 0.5,
		"nothing has changed 1.9 s into the telegraph (%.2f)" % float(chem(Vector3(5, 5.75, 4)).charge))
	check(await until(0.5, func() -> bool: return float(chem(Vector3(5, 5.75, 4)).charge) > 0.3),
		"after 2 s the steel post holds charge (%.2f)" % float(chem(Vector3(5, 5.75, 4)).charge))
	c.world.dig_box(Transform3D(Basis(), Vector3(5, 4.5, 4)), Vector3(0.75, 2.4, 0.75), 250, true)
	await day()

	# concrete roof: craters ~2 m and pulses a player on wet floor within 8 m
	var roof_center := Vector3(-6, 5, 0)
	block(roof_center, Mat.CONCRETE, Vector3(3, 0.5, 3)) # top at y = 5.5
	await settle(c.world)
	c.world.add_element_sphere(Vector3(-6, 5.5, 0), 1.5, {"wetness": 1.0}, 4.0, 20.0)
	await wait(0.2)
	night([&"thunder"], 2.0)
	p.global_position = Vector3(0, 2.1, 0)
	reset_player()
	p.chem.wet = 1.0
	c.world.add_element_sphere(Vector3(0, 2.1, 0), 1.5, {"wetness": 1.0}, 4.0, 20.0)
	await step(2)
	var booms: Array[float] = []
	var boom_cb := func(at: Vector3, r: float, _info: Dictionary) -> void:
		if Vector2(at.x + 6.0, at.z).length() < 1.5:
			booms.append(r)
	c.world.exploded.connect(boom_cb)
	warned.clear()
	w.strike()
	check(warned.size() == 1 and Vector2(warned[0].x + 6.0, warned[0].z).length() < 1.5 and warned[0].y > 5.0,
		"strike warns at the soaked concrete roof (%s)" % [warned])
	await wait(2.2)
	c.world.exploded.disconnect(boom_cb)
	var center_hit := c.world.raycast(Vector3(-6, 9, 0), Vector3.DOWN, 4.0)
	var rim_hit := c.world.raycast(Vector3(-3.6, 9, 0), Vector3.DOWN, 4.0)
	check(center_hit.is_empty() and not rim_hit.is_empty(),
		"the strike blasts a ~2 m hole in the concrete roof (center=%s rim=%s)" % [center_hit, rim_hit])
	check(booms.size() == 1 and is_equal_approx(booms[0], Weather.CRATER),
		"with a 2 m crater (booms=%s)" % [booms])
	check(is_equal_approx(p.health, 100.0 - Weather.PULSE),
		"a player on wet floor within 8 m takes the pulse (%.1f)" % p.health)
	c.world.dig_box(Transform3D(Basis(), roof_center), Vector3(3.5, 1, 3.5), 250, true)
	await day()

	# direct bolt at +80 m above the flood: full body strength
	p.global_position = Vector3(0, 2.1, 0)
	reset_player()
	p.chem.wet = 1.0
	p.chem.charged = 0.0
	p.velocity = Vector3.ZERO
	await step(5)
	night([&"thunder"], 2.0)
	p.chem.wet = 1.0
	await step(1)
	warned.clear()
	w.strike()
	check(warned.size() == 1 and warned[0].distance_to(p.global_position + Vector3.UP) < 1.0,
		"strike warns on the wet player at +80 m (%s)" % [warned])
	await wait(2.2)
	check(absf(p.health - 45.0) <= 1.0,
		"the bolt takes 55 HP at full body strength (health %.1f)" % p.health)
	await day()

	# wet player in open air with no floor under the target: only the bolt, no crater or spark in mid-air
	p.global_position = Vector3(0, 10, 0)
	reset_player()
	p.velocity = Vector3.ZERO
	p.chem.wet = 1.0
	var air_booms: Array[float] = []
	var air_cb := func(at: Vector3, r: float, _info: Dictionary) -> void:
		air_booms.append(r)
	c.world.exploded.connect(air_cb)
	w._resolve_strike(p.global_position + Vector3.UP, {})
	c.world.exploded.disconnect(air_cb)
	check(air_booms.is_empty(), "a strike over water or open air does not explode in mid-air (booms=%s)" % [air_booms])
	check(absf(p.health - 45.0) <= 1.0, "an airborne target takes only the bolt (health %.1f)" % p.health)
	await day()

	# rubber pad under the struck spot: insulated, and the pad is charged
	var pad_center := Vector3(0, 2.0, 0)
	block(pad_center, Mat.RUBBER, Vector3(1.5, 0.5, 1.5))
	await settle(c.world)
	var pad_hit: Dictionary = c.world.raycast(Vector3(0, 5, 0), Vector3.DOWN, 5.0)
	var pad_top: Vector3 = pad_hit.position if not pad_hit.is_empty() else Vector3(0, 2.5, 0)
	p.global_position = pad_top + Vector3(0, 0.1, 0)
	reset_player()
	p.chem.wet = 1.0
	p.velocity = Vector3.ZERO
	await step(10)
	night([&"thunder"], pad_top.y)
	p.chem.wet = 1.0
	await step(1)
	warned.clear()
	w.strike()
	check(warned.size() == 1 and Vector2(warned[0].x - p.global_position.x, warned[0].z - p.global_position.z).length() < 1.0,
		"strike warns over the rubber pad (%s)" % [warned])
	await wait(2.2)
	check(is_equal_approx(p.health, 100.0), "a rubber pad insulates the player (health %.1f)" % p.health)
	check(c.charged_rubber.is_charged(pad_top), "and harvests the strike as charged rubber")
	c.world.dig_box(Transform3D(Basis(), pad_center), Vector3(2.0, 0.75, 2.0), 250, true)
	p.chem.wet = 0.0
	await day()

	# wet player on a concrete roof: the player is the target and the roof craters under the bolt
	var roof2 := Vector3(-6, 5, 0)
	block(roof2, Mat.CONCRETE, Vector3(3, 0.5, 3)) # top at y = 5.5
	await settle(c.world)
	p.global_position = Vector3(-6, 5.6, 0)
	reset_player()
	p.chem.wet = 1.0
	p.velocity = Vector3.ZERO
	await step(10)
	night([&"thunder"], 2.0)
	p.chem.wet = 1.0
	await step(1)
	warned.clear()
	w.strike()
	check(warned.size() == 1 and warned[0].distance_to(p.global_position + Vector3.UP) < 1.0,
		"strike warns on the wet player on the concrete roof (%s)" % [warned])
	await wait(2.2)
	var c_hit := c.world.raycast(Vector3(-6, 9, 0), Vector3.DOWN, 4.0)
	var r_hit := c.world.raycast(Vector3(-3.6, 9, 0), Vector3.DOWN, 4.0)
	check(c_hit.is_empty() and not r_hit.is_empty(),
		"a wet player target craters the concrete roof ~2 m (center=%s rim=%s)" % [c_hit, r_hit])
	c.world.dig_box(Transform3D(Basis(), roof2), Vector3(3.5, 1, 3.5), 250, true)
	await day()

	# oiled foundation under a wet player: the charge spark detonates the oil
	var oil_pad := Vector3(-16, 4, 0)
	block(oil_pad, Mat.FOUNDATION, Vector3(2.5, 0.5, 2.5)) # top at y = 4.5
	await settle(c.world)
	c.world.add_element_sphere(Vector3(-16, 4.6, 0), 1.5, {"oil": 1.0}, 4.0, 20.0)
	await wait(0.7)
	var oil_booms: Array[float] = []
	var oil_cb := func(at: Vector3, r: float, _info: Dictionary) -> void:
		if Vector2(at.x + 16.0, at.z).length() < 2.0 and r > Weather.CRATER:
			oil_booms.append(r)
	c.world.exploded.connect(oil_cb)
	p.global_position = Vector3(-16, 4.6, 0)
	reset_player()
	p.chem.wet = 1.0
	p.velocity = Vector3.ZERO
	p.peak_y = p.global_position.y # fresh scenario: drop the previous blast launch's fall peak
	await step(10)
	night([&"thunder"], 4.5)
	p.chem.wet = 1.0
	await step(1)
	warned.clear()
	w.strike()
	await wait(2.2)
	check(float(chem(Vector3(-16, 4.25, 0)).get("charge", 0.0)) > 0.5,
		"the player-target strike sparks the floor under it (%.2f)" % float(chem(Vector3(-16, 4.25, 0)).get("charge", 0.0)))
	await until(1.5, func() -> bool: return not oil_booms.is_empty())
	c.world.exploded.disconnect(oil_cb)
	check(not oil_booms.is_empty(), "and the spark detonates the oiled foundation (booms=%s)" % [oil_booms])
	c.world.dig_box(Transform3D(Basis(), oil_pad), Vector3(3.0, 1, 3.0), 250, true)
	p.global_position = Vector3(0, 2.1, 0)
	p.velocity = Vector3.ZERO
	reset_player()
	p.chem.wet = 0.0
	await day()


func _cold() -> void:
	print("cold")
	block(Vector3(-5, 4, 4), Mat.RUBBLE, Vector3(1.5, 0.5, 1.5))
	await settle(c.world)
	c.world.add_element_sphere(Vector3(-5, 4.5, 4), 2.0, {"wetness": 0.7}, 1.0, 8.0)
	await wait(1.2)
	var swimmer := player(c, Vector3(20, c.flood.level, 20))
	p.chem.frozen = 0.0
	night([&"cold"], 4.5)
	p.global_position = Vector3(0, 4.5, 0) # the cold is as deep as the highest player is high
	block(Vector3(0, 3.0, 0), Mat.CONCRETE, Vector3(1, 1, 1))
	swimmer.global_position = Vector3(20, c.flood.level - 0.6, 20)
	await wait(6.0)
	check(c.world.get_ambient_temperature() == 20.0, "the cold is in the places, not the world's air (%.1f)" % c.world.get_ambient_temperature())
	var solid := inside_material(c.world, Vector3(-5, 4.25, 4)) # a ray reads the air over it, which stays what was built
	check(solid == Mat.PERMAFROST, "a wet rubble roof freezes to permafrost (%d)" % solid)
	check(p.chem.frozen == 0.0, "standing on dry ground in it does not freeze you (%.2f)" % p.chem.frozen)
	swimmer.global_position = Vector3(20, c.flood.level - 0.6, 20)
	swimmer.chem.frozen = 0.0
	c.world.ambient_temperature = -15.0 # were the air cold, the water still would not feel it
	c.hazards.add(swimmer.global_position, Mat.FUEL, {})
	await wait(0.5)
	check(c.hazards.at(swimmer.global_position).temperature >= 0.0 and swimmer.chem.frozen == 0.0,
		"nor does swimming through a slick (%.1f, %.2f)" % [c.hazards.at(swimmer.global_position).temperature, swimmer.chem.frozen])
	c.hazards.add(swimmer.global_position, Mat.WATER, {"frost": 1.0})
	check(c.hazards.at(swimmer.global_position).temperature < 0.0, "chilled water still does")
	c.world.ambient_temperature = 20.0
	swimmer.queue_free()
	c.world.dig_box(Transform3D(Basis(), Vector3(0, 3.1, 0)), Vector3(1.1, 1.1, 1.1), 250, true) # the perch goes
	await day()


## The top cell of a concrete roof built with its middle at `at`.
func roof(at: Vector3) -> Vector3:
	block(at, Mat.CONCRETE, Vector3(2, 0.5, 2))
	return at + Vector3(0, 0.25, 0)


## One front over two roofs 24 m apart in height, the flood at 0: about 0.1 and 0.35 of its strength.
func _by_height() -> void:
	print("by height")
	p.global_position = Vector3(0, 2.1, 0)
	var warm_low := roof(Vector3(-12, 4, -12))
	var warm_high := roof(Vector3(-12, 28, 0))
	var cold_low := roof(Vector3(12, 4, -12))
	var cold_high := roof(Vector3(12, 28, 0))
	await settle(c.world)
	night([&"heat"], 2.0)
	c.flood.level = 0.0
	await wait(10.0)
	var low := float(chem(warm_low).temperature)
	var high := float(chem(warm_high).temperature)
	check(low > 21.0 and high > low + 3.0 and high < 45.0, "heat warms a low roof a little, a high one more (%.1f, %.1f)" % [low, high])
	check(c.world.get_ambient_temperature() == 20.0, "and leaves the world's air alone (%.1f)" % c.world.get_ambient_temperature())
	await day()

	for at: Vector3 in [cold_low, cold_high]:
		c.world.add_element_sphere(at, 2.0, {"wetness": 0.8}, 1.0, 8.0)
	await wait(1.2)
	night([&"cold"], 2.0)
	c.flood.level = 0.0
	var froze := [INF, INF] # seconds until each is frosted through half
	var t0 := Time.get_ticks_msec()
	await until(40.0, func() -> bool:
		for i in 2:
			if froze[i] == INF and float(chem([cold_low, cold_high][i]).frost) > 0.5:
				froze[i] = (Time.get_ticks_msec() - t0) / 1000.0
		return froze[0] < INF and froze[1] < INF)
	check(froze[1] < 15.0, "a wet roof part way up freezes (%.1f s)" % froze[1])
	check(froze[0] < 40.0, "so does one at the waterline (%.1f s)" % froze[0])
	check(froze[0] > froze[1] * 1.5, "gently: it takes longer low down (%.1f s)" % froze[0])
	p.global_position = Vector3(0, 2.1, 0)
	await wait(3.0)
	check(float(chem(cold_high).frost) > 0.5, "the high ice stays with the player low (%.2f)" % chem(cold_high).frost)
	await day()


## The temperature of a fresh roof's top cell six seconds after it was driven with `values`, under `fronts`.
func after(at: Vector3, fronts: Array, values: Dictionary) -> float:
	var top := roof(at)
	await settle(c.world)
	night(fronts, top.y) # full strength
	c.world.add_element_sphere(top, 1.5, values, 1.0, 8.0)
	await wait(7.0)
	var t := float(chem(top).temperature)
	await day()
	return t


## A front only takes a place toward its own temperature, never back from past it.
func _no_pull_back() -> void:
	print("never the other way")
	p.global_position = Vector3(0, 2.1, 0)
	var hot := {"temperature": 700.0}
	var clear := await after(Vector3(-6, 4, -13), [], hot)
	var heat := await after(Vector3(6, 4, -13), [&"heat"], hot)
	check(clear > 200.0 and heat >= clear * 0.95, "a hot roof cools no faster under a heat front (%.0f, clear %.0f)" % [heat, clear])
	var bitter := {"temperature": -60.0, "wetness": 0.8}
	clear = await after(Vector3(-6, 4, 13), [], bitter)
	var cold := await after(Vector3(6, 4, 13), [&"cold"], bitter)
	check(clear < -30.0 and cold <= clear * 0.95, "a bitter one warms no faster under a cold front (%.0f, clear %.0f)" % [cold, clear])


func _heat_and_fog() -> void:
	print("heat")
	p.global_position = Vector3(0, 2.1, 0)
	var deck := roof(Vector3(5, 4, -6)) # fresh: the ground still has the cold's ice on it
	await settle(c.world)
	c.world.add_element_sphere(deck, 1.0, {"wetness": 0.9}, 0.5, 8.0)
	await wait(0.7)
	var before := float(chem(deck).wetness)
	night([&"heat"], deck.y)
	await step(3)
	var dried := await until(8.0, func() -> bool: return float(chem(deck).wetness) < 0.1) # by itself, 40 s
	check(before > 0.3 and dried, "a wet roof dries fast (%.2f to %.2f)" % [before, chem(deck).wetness])
	await wait(3.0)
	check(w.heat_active() and float(chem(deck).temperature) > 30.0 and c.world.get_ambient_temperature() == 20.0,
		"at full strength it is hot, the air left alone (%.1f)" % chem(deck).temperature)
	await day()
	check(not w.heat_active(), "all put back")

	print("fog")
	var clear := c.environment.fog_density
	var far := Vector3(40, 30, 0)
	check(not Sight.blocked(Vector3(0, 30, 0), far), "40 m is seen on a clear night")
	night([&"fog"], 2.0)
	await step(3)
	check(c.environment.fog_density > clear * 10.0, "the fog thickens (%.4f)" % c.environment.fog_density)
	check(Sight.blocked(Vector3(0, 30, 0), far) and not Sight.blocked(Vector3(0, 30, 0), Vector3(20, 30, 0)),
		"fog limits sight to 25 m")
	await day()
	check(is_equal_approx(c.environment.fog_density, clear) and not Sight.blocked(Vector3(0, 30, 0), far), "and clears")
	night([&"fog", &"heat"], 2.0)
	await step(3)
	w.queue_free()
	await step(3)
	check(not Sight.blocked(Vector3(0, 30, 0), far),
		"leaving the run clears what outlives it")
	w = Weather.new()
	w.city = c
	w.clock = clock
	_root.add_child(w)


func _wind() -> void:
	print("wind")
	reset_player()
	night([&"wind"], 2.0)
	var way := w.heading
	check(is_zero_approx(way.y) and is_equal_approx(way.length(), 1.0), "it has a level direction (%s)" % way)
	p.global_position = Vector3(-6, 2.1, -6)
	var from := p.global_position
	await wait(1.0)
	check((p.global_position - from).dot(way) > 0.5, "it blows a player downwind (%s)" % (p.global_position - from))
	await day()
	p.global_position = Vector3(-4, 2.05, -4)
	p.velocity = Vector3.ZERO
	await step(3)
	from = p.global_position
	await wait(0.5)
	check(p.global_position.distance_to(from) < 0.3, "and dies down by day")


func _surge() -> void:
	print("surge")
	clock.night = 3
	var t: Array[StringName] = [&"surge"]
	w.tonight = t
	var level := c.flood.level
	await _night_rise()
	check(is_equal_approx(c.flood.level - level, 1.5 * RunClock.RISES[2]), "a surge night rises half as far again (%.1f)" % (c.flood.level - level))
	clock.night = 3
	t = []
	w.tonight = t
	level = c.flood.level
	await _night_rise()
	check(is_equal_approx(c.flood.level - level, RunClock.RISES[2]), "and the next does not")


## Whether a surge-steam particle placeholder is emitting.
func _steaming() -> bool:
	for n in w.get_children():
		if n is CPUParticles3D and n.name == &"SurgeSteam" and (n as CPUParticles3D).emitting:
			return true
	return false


## Builds a concrete floor with its top at `top` and, when `roofed`, a roof 2 m above it.
func _room(at: Vector2, top: float, roofed: bool) -> void:
	block(Vector3(at.x, top - 0.5, at.y), Mat.CONCRETE, Vector3(2, 0.5, 2))
	if roofed:
		block(Vector3(at.x, top + 2.5, at.y), Mat.CONCRETE, Vector3(2, 0.5, 2))


func _surge_steam() -> void:
	print("surge steam")
	reset_player()
	var flood := 2.0
	c.flood.level = flood
	clock.night = 3
	var t: Array[StringName] = [&"surge"]
	w.tonight = t
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / float(clock.durations[RunClock.NIGHT]), true)
	check(w.squall() == &"squall", "a forced surge night is in a squall")

	var low := Vector2(30, 30)
	_room(low, flood + 3.0, true)
	var high := Vector2(30, 40)
	_room(high, flood + 20.0, true)
	await settle(c.world)

	p.global_position = Vector3(low.x, flood + 3.05, low.y)
	p.velocity = Vector3.ZERO
	reset_player()
	await step(5)
	check(absf(p.global_position.y - (flood + 3.0)) < 0.2, "the player stands 3 m above the flood (y=%.2f)" % p.global_position.y)
	reset_player()
	await step(60)
	var lost := 100.0 - p.health
	check(lost >= 9.0 and lost <= 11.0, "under a roof 3 m above the flood takes about 10 HP a second (%.1f)" % lost)
	check(_steaming(), "dark red-orange steam particles mark the scalded player")

	c.world.dig_box(Transform3D(Basis(), Vector3(low.x, flood + 5.5, low.y)), Vector3(2.5, 1, 2.5), 250, true)
	await settle(c.world)
	p.global_position = Vector3(low.x, flood + 3.05, low.y)
	p.velocity = Vector3.ZERO
	await step(5)
	reset_player()
	await step(60)
	check(is_equal_approx(p.health, 100.0), "with no roof there is no steam damage (%.1f)" % p.health)
	check(not _steaming(), "and no steam particles")

	p.global_position = Vector3(high.x, flood + 20.05, high.y)
	p.velocity = Vector3.ZERO
	await step(5)
	check(absf(p.global_position.y - (flood + 20.0)) < 0.2, "the player stands 20 m above the flood (y=%.2f)" % p.global_position.y)
	reset_player()
	await step(60)
	check(is_equal_approx(p.health, 100.0), "under a roof 20 m above the flood there is no steam damage (%.1f)" % p.health)
	await day()


## Runs the last second of tonight: its whole rise, quickly.
func _night_rise() -> void:
	clock.set_phase_progress(RunClock.DUSK, 0.0, true)
	clock.set_phase_progress(RunClock.NIGHT, 1.0 - 1.0 / float(clock.durations[RunClock.NIGHT]))
	await wait(1.2)
	clock.set_phase_progress(RunClock.DAY, 0.0, true)


func _horizon() -> void:
	print("horizon")
	var shapes := {}
	for f in Weather.FRONTS:
		shapes[FrontSky.outline(f)] = FrontSky.TINT[f]
	check(shapes.size() == 8 and shapes.values().all(func(a: Color) -> bool: return shapes.values().count(a) == 1),
		"each front has its own outline and tint")
	var t: Array[StringName] = [&"thunder", &"cold"]
	w.tonight = t
	clock.set_phase_progress(RunClock.DAY, 0.2, true)
	var sky := w.get_node(^"FrontSky") as FrontSky
	sky.refresh()
	check(not sky.visible, "no silhouette in the morning")
	clock.set_phase_progress(RunClock.DAY, 0.8, true)
	sky.refresh()
	check(sky.visible and sky.get_child_count() == 2, "two on the horizon after midday (%d)" % sky.get_child_count())
	var mid := (sky.get_child(0) as MeshInstance3D).get_aabb()
	mid = (sky.get_child(0) as MeshInstance3D).transform * mid
	check(mid.get_center().normalized().dot(-w.heading) > 0.5, "upwind, where the front comes from")
