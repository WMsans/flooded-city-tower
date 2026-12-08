# tests/run.sh run
# A run: five cycles of day, dusk, night and dawn, the flood up 16, 20, 24, 28 and 32 m in the nights; won at the fifth
# dawn; lost, once, to a second fall in the run; restarted on the same seed or a new one.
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


func _run() -> void:
	print("five nights")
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
	check(is_equal_approx(city.flood.level, start_level + 120.0), "the flood rose 120 m in all (%.1f)" % (city.flood.level - start_level))
	await step(3)
	check(ends == [&"won"], "won once, at the last dawn (%s)" % [ends])

	print("one night's rise")
	check(is_equal_approx(after_night_1[0] - start_level, 16.0), "night 1 rises 16 m (%.1f)" % (after_night_1[0] - start_level))
	main.queue_free()
	await step(3)

	print("lost once")
	main = await game()
	state = main.get_node("RunState")
	var p: Player = main.get_node("Player")
	ends = record(state)
	state.down(p)
	state.down(p)
	await step(3)
	check(ends == [&"downed"], "two downs in one frame end the run, once (%s)" % [ends])
	main.queue_free()
	await step(3)
	main = await game()
	var fresh := _count(_root) # what a fresh start holds
	state = main.get_node("RunState")
	clock = main.get_node("RunClock")
	p = main.get_node("Player")
	p.active = false
	ends = record(state)
	state.down(p)
	check(await until(20.0, func() -> bool: return clock.night == 3), "night 3")
	check(ends.is_empty(), "one fall is not the end")
	state.down(p)
	await step(3)
	check(ends == [&"downed"], "two downs end the run, once (%s)" % [ends])
	check(state.downs == 2, "downs are not reset at dawn")

	print("down at night")
	main.queue_free()
	await step(3)
	main = await game()
	clock = main.get_node("RunClock")
	state = main.get_node("RunState")
	city = main.get_node("City")
	p = main.get_node("Player")
	p.active = false
	ends = record(state)
	start_level = city.flood.level
	await until(10.0, func() -> bool: return clock.phase == RunClock.NIGHT)
	await wait(0.5)
	p.hurt(100.0)
	await step(2)
	check(clock.phase == RunClock.DAY and clock.night == 2, "skipped to the next day (%d, %d)" % [clock.phase, clock.night])
	check(is_equal_approx(city.flood.level, start_level + 16.0), "with night 1's full rise (%.1f)" % (city.flood.level - start_level))
	await wait(0.5)
	check(is_equal_approx(city.flood.level, start_level + 16.0), "and no more (%.1f)" % (city.flood.level - start_level))
	check(p.state != Player.DOWN, "and the player is up")
	check(ends.is_empty() and state.downs == 1, "one down is not the end")
	main.queue_free()
	await step(3)

	print("down at dusk")
	main = await game()
	clock = main.get_node("RunClock")
	city = main.get_node("City")
	p = main.get_node("Player")
	p.active = false
	start_level = city.flood.level
	await until(10.0, func() -> bool: return clock.phase == RunClock.DUSK)
	p.hurt(100.0)
	await step(2)
	check(clock.phase == RunClock.DAY and clock.night == 2 and is_equal_approx(city.flood.level, start_level + 16.0),
		"a down at dusk still applies the night's whole rise, once (%.1f)" % (city.flood.level - start_level))
	await wait(0.5)
	check(is_equal_approx(city.flood.level, start_level + 16.0), "and no more (%.1f)" % (city.flood.level - start_level))

	print("down on the last night")
	main.queue_free()
	await step(3)
	main = await game()
	clock = main.get_node("RunClock")
	state = main.get_node("RunState")
	p = main.get_node("Player")
	p.active = false
	ends = record(state)
	clock.night = RunClock.NIGHTS
	await until(10.0, func() -> bool: return clock.phase == RunClock.DUSK)
	p.hurt(100.0)
	await step(2)
	check(ends == [&"last"], "a first down on the last night ends the run, unrescued (%s)" % [ends])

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


func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count(k)
	return c
