# tests/run.sh run
# A run: five cycles of day, dusk, night and dawn, the flood up 22, 32, 42, 42 and 42 m in the nights; won at the fifth
# dawn, with flotsam washed up at each; lost, once, at the first death; restarted on the same seed or a new one.
extends TestLib

const SHORT := {RunClock.DAY: 2.0, RunClock.DUSK: 0.5, RunClock.NIGHT: 2.0}


func game(run_seed := 7) -> Node:
	var main: Node = load("res://game/main.tscn").instantiate()
	main.get_node("City").run_seed = run_seed
	(main.get_node("RunClock") as RunClock).durations = SHORT.duplicate()
	_root.add_child(main)
	await (main.get_node("City") as CityWorld).ready_to_play
	await step(5)
	return main


func record(state: RunState) -> Array:
	var out := []
	state.won.connect(func() -> void: out.append(&"won"))
	state.lost.connect(func(why: StringName) -> void: out.append(why))
	return out


## Ends this night now.
func dawn(clock: RunClock) -> void:
	var night := clock.night
	clock.set_phase_progress(RunClock.NIGHT, 1.0, true)
	await until(5.0, func() -> bool: return clock.night != night)
	await step(2)


func _run() -> void:
	print("five nights")
	check(RunClock.RISES == [22.0, 32.0, 42.0, 42.0, 42.0], "flood curve")
	var main := await game()
	var clock: RunClock = main.get_node("RunClock")
	var state: RunState = main.get_node("RunState")
	var city: CityWorld = main.get_node("City")
	(main.get_node("Player") as Player).active = false
	var phases := []
	var start_level := city.flood.level
	var after_night_1 := [NAN]
	clock.phase_changed.connect(func(p: int) -> void:
		phases.append(p)
		if p == RunClock.DAWN and is_nan(after_night_1[0]):
			after_night_1[0] = city.flood.level)
	var ends := record(state)
	check(clock.phase == RunClock.DAY and clock.night == 1, "it starts by day, on night 1")
	check(await until(40.0, func() -> bool: return not ends.is_empty()), "and comes to an end")
	check(phases.count(RunClock.DAWN) == 5 and phases.count(RunClock.NIGHT) == 5, "five nights, five dawns (%s)" % [phases])
	check(phases.slice(0, 4) == [RunClock.DUSK, RunClock.NIGHT, RunClock.DAWN, RunClock.DAY], "a dawn leads into the next day")
	check(clock.night == 5, "the last cycle is night 5")
	var rise := 0.0 # 180 m, and half a night's again for each surge in the seed's weather
	for n in RunClock.NIGHTS:
		rise += RunClock.RISES[n] * (Weather.SURGE if Weather.schedule(city.run_seed)[n].has(&"surge") else 1.0)
	check(is_equal_approx(city.flood.level, start_level + rise), "the flood rose %.0f m in all (%.1f)" % [rise, city.flood.level - start_level])
	await step(3)
	check(ends == [&"won"], "won once, at the last dawn (%s)" % [ends])

	print("one night's rise")
	check(is_equal_approx(after_night_1[0] - start_level, 22.0), "night 1 rises 22 m (%.1f)" % (after_night_1[0] - start_level))
	main.queue_free()
	await step(3)

	print("dawn flotsam")
	main = await game()
	clock = main.get_node("RunClock")
	city = main.get_node("City")
	var p: Player = main.get_node("Player")
	p.active = false
	var before := city.debris.get_children()
	await dawn(clock)
	var washed := city.debris.get_children().filter(func(n: Node) -> bool: return not before.has(n))
	check(washed.size() == 6, "6 pieces at a dawn (%d)" % washed.size())
	check(RunClock.FLOTSAM_MATS == [Mat.FOAM, Mat.TIMBER], "dawn flotsam mats are FOAM and TIMBER")
	check(washed.all(func(n: RigidBody3D) -> bool: return n.get_meta(&"material_id") in [Mat.FOAM, Mat.TIMBER]), "every dawn flotsam piece is FOAM or TIMBER")
	check(washed.all(func(n: RigidBody3D) -> bool:
		return Vector2(n.global_position.x - p.global_position.x, n.global_position.z - p.global_position.z).length() <= 60.5 \
			and absf(n.global_position.y - city.flood.level) < 1.0), "on the waterline within 60 m of the player")
	var once := func() -> Array: # one dawn's wash-up, where each piece lies and what it is
		var had := city.debris.get_children()
		clock._wash_up()
		return city.debris.get_children().filter(func(n: Node) -> bool: return not had.has(n)).map(func(n: Node3D) -> Array:
			return [n.global_position.snappedf(0.01), n.get_meta(&"material_id")])
	seed(1)
	var first: Array = once.call()
	seed(2)
	check(first.size() == 6 and once.call() == first, "the seed's own: the same dawn washes up the same, whatever else drew on chance")
	while city.debris.piece_count() < TerrainDebris.MAX_PIECES - 2:
		city.debris.spawn_piece(Vector3(0, 40, 0), Mat.TIMBER)
	var oldest: Node = city.debris.get_child(0)
	await dawn(clock)
	check(city.debris.piece_count() == TerrainDebris.MAX_PIECES and is_instance_valid(oldest) and not oldest.is_queued_for_deletion(),
		"only up to the budget, evicting nothing (%d)" % city.debris.piece_count())
	main.queue_free()
	await step(3)

	print("dawn heal")
	main = await game()
	clock = main.get_node("RunClock")
	p = main.get_node("Player")
	p.active = false
	p.hurt(40.0)
	check(is_equal_approx(p.health, 60.0), "player hurt to 60 HP")
	await wait(1.0)
	check(is_equal_approx(p.health, 60.0), "no passive regen during the day (%.1f)" % p.health)
	var heal_signals := []
	p.health_changed.connect(func(h: float) -> void: heal_signals.append(h))
	await dawn(clock)
	check(is_equal_approx(p.health, 100.0) and heal_signals.has(100.0), "dawn heals living player to 100 HP and emits health_changed")
	main.queue_free()
	await step(3)

	print("the first death")
	main = await game()
	var fresh := _count(_root) # what a fresh start holds
	clock = main.get_node("RunClock")
	city = main.get_node("City")
	state = main.get_node("RunState")
	p = main.get_node("Player")
	p.active = false
	ends = record(state)
	await until(10.0, func() -> bool: return clock.phase == RunClock.NIGHT)
	check(city.flood.harmful, "flood is harmful during NIGHT")
	p.hurt(100.0)
	check(ends == [&"died"], "loses the run at once (%s)" % [ends])
	var screen := main.get_node_or_null(^"EndScreen")
	check(screen != null and (screen.get_node(^"Panel/Box/Title") as Label).text == "You died.", "and says so")
	await step(3)
	check(clock.phase == RunClock.NIGHT and clock.night == 1, "the night is not skipped")
	await until(10.0, func() -> bool: return clock.night == 2)
	check(p.state == Player.DEAD and ends == [&"died"], "no one gets up at dawn (%s)" % [ends])

	print("again")
	var old_seed: int = (main.get_node("City") as CityWorld).run_seed
	var next: Node = main.restart(true)
	await step(5)
	check(not is_instance_valid(main) or main.is_queued_for_deletion(), "the old run is gone")
	check((next.get_node("City") as CityWorld).run_seed == old_seed, "same seed")
	await (next.get_node("City") as CityWorld).ready_to_play
	await step(10)
	check(_count(_root) == fresh, "nothing of the old run is left (%d nodes, a fresh start has %d)" % [_count(_root), fresh])
	var other: Node = next.restart(false)
	await step(5)
	check((other.get_node("City") as CityWorld).run_seed != old_seed, "a new seed")

	print("clean restart mid-run")
	main = await game()
	clock = main.get_node("RunClock")
	city = main.get_node("City")
	p = main.get_node("Player")
	var w := main.get_node(^"Weather") as Weather
	var rubber_spot := Vector3(40.0, 10.0, 40.0)
	city.charged_rubber.charge(rubber_spot, 1.5)
	var yaw := city.generator.get_starter_pier_yaw()
	var along := Vector3(cos(yaw), 0.0, sin(yaw))
	var build_target := along * 8.0 + Vector3(0.0, 2.0, 0.0)
	p.global_position = along * 6.0 + Vector3(0.0, 2.1, 0.0)
	await step(2)
	stock(p, Mat.FOAM, 10)
	p.look_at_point(build_target)
	await step(2)
	p.sprayer.spray_once()
	await until(1.5, func() -> bool: return city.built.has(build_target))
	clock.durations = {RunClock.DAY: 300.0, RunClock.DUSK: 60.0, RunClock.NIGHT: 150.0}
	var fronts: Array[StringName] = [&"surge", &"fog"]
	w.tonight = fronts
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / float(clock.durations[RunClock.NIGHT]), true)
	await step(5)
	check(city.charged_rubber.is_charged(rubber_spot) and city.built.has(build_target),
		"old run has charged rubber and a built cell")
	check(Sight.reach < INF and is_equal_approx(clock.rise_scale, Weather.SURGE),
		"old run has fog sight and a surge rise (%.1f, %.2f)" % [Sight.reach, clock.rise_scale])
	var old_exposure := p.get_node(^"Exposure")
	old_exposure.set(&"cold", 1.0)
	old_exposure.set(&"heat", 1.0)
	var old_ice: RigidBody3D = city.sea_ice.crust(Vector3(40.0, city.flood.level, 40.0))
	check(old_ice != null and not city.sea_ice._crusts.is_empty(), "old run has a sea-ice crust")
	var next_clean: Node = main.restart(true)
	check(not city.charged_rubber.is_charged(rubber_spot) and not city.built.has(build_target),
		"restart clears the old run's charged rubber and built cells at once")
	check(Sight.reach == INF and is_equal_approx(clock.rise_scale, 1.0),
		"restart resets sight and rise at once (%.1f, %.2f)" % [Sight.reach, clock.rise_scale])
	check(w.squall() == &"lull" and is_zero_approx(w.gust()),
		"restart clears the old run's squall at once (%s, %.2f)" % [w.squall(), w.gust()])
	check(is_zero_approx(city.erosion._acc) and city.sea_ice._crusts.is_empty(),
		"restart clears the old run's erosion clocks and sea ice at once")
	await step(5)
	await (next_clean.get_node("City") as CityWorld).ready_to_play
	await step(10)
	var clean_city := next_clean.get_node("City") as CityWorld
	var clean_clock := next_clean.get_node("RunClock") as RunClock
	var clean_weather := next_clean.get_node(^"Weather") as Weather
	check(not clean_city.charged_rubber.is_charged(rubber_spot), "new run has no charged rubber")
	check(not clean_city.built.has(build_target), "new run has no built cells")
	check(Sight.reach == INF, "new run sees without fog limit (%.1f)" % Sight.reach)
	check(is_equal_approx(clean_clock.rise_scale, 1.0), "new run has no surge rise (%.2f)" % clean_clock.rise_scale)
	check(clean_weather.squall() == &"lull" and is_zero_approx(clean_weather.gust()),
		"new run is in a lull with no gust (%s, %.2f)" % [clean_weather.squall(), clean_weather.gust()])
	var clean_exposure := (next_clean.get_node(^"Player") as Player).get_node(^"Exposure")
	check(is_zero_approx(float(clean_exposure.get(&"cold"))) and is_zero_approx(float(clean_exposure.get(&"heat"))),
		"new run starts with empty exposure")


func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count(k)
	return c
