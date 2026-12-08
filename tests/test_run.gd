# tests/run.sh run
# A run: day, dusk, night, dawn; the flood up 6 m in the night; won at dawn; lost, once, to a second fall before dawn; restarted on the same seed or a new one.
extends TestLib

const SHORT := {RunClock.DAY: 3.0, RunClock.DUSK: 1.0, RunClock.NIGHT: 3.0}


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
	print("a run won")
	var main := await game()
	var clock: RunClock = main.get_node("RunClock")
	var state: RunState = main.get_node("RunState")
	var city: CityWorld = main.get_node("City")
	var phases := []
	clock.phase_changed.connect(func(p: int) -> void: phases.append(p))
	var ends := record(state)
	check(clock.phase == RunClock.DAY, "it starts by day")
	var start_level := city.flood.level
	check(await until(10.0, func() -> bool: return clock.phase == RunClock.DAWN), "and comes to dawn")
	check(phases == [RunClock.DUSK, RunClock.NIGHT, RunClock.DAWN], "through dusk and night (%s)" % [phases])
	check(is_equal_approx(city.flood.level, start_level + 6.0), "the flood rose 6 m in the night (%.2f)" % city.flood.level)
	await step(3)
	check(ends == [&"won"], "won, once (%s)" % [ends])
	main.queue_free()
	await step(3)

	print("down")
	main = await game()
	state = main.get_node("RunState")
	var p: Player = main.get_node("Player")
	ends = record(state)
	p.hurt(100.0)
	await step(3)
	check(ends.is_empty(), "one fall is not the end")
	main.get_node("RunClock").phase = RunClock.DUSK # still the same night
	state.down(p)
	await step(3)
	check(ends == [&"downed"], "a second before dawn is (%s)" % [ends])
	main.queue_free()
	await step(3)
	main = await game()
	var fresh := _count(_root) # what a fresh start holds
	state = main.get_node("RunState")
	clock = main.get_node("RunClock")
	ends = record(state)
	state.down(main.get_node("Player"))
	check(await until(10.0, func() -> bool: return clock.phase == RunClock.DAWN), "dawn")
	await step(3)
	check(ends == [&"won"], "one fall and then dawn: won (%s)" % [ends])
	check(state.downs == 0, "and the count starts again")

	print("restart")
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
