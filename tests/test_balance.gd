# LIMIT=4000 tests/run.sh balance   (whole nights in real time: about 2.5 minutes a night; not in the default run)
# tests/run.sh balance -- --bot=a --seeds=1     (or --bot=b)
# The swarm's balance, a night 2 (70 climbers, 150 s) on seeds 1-3, the flood held still: bot A, standing on the pad
# doing nothing, goes down before dawn; bot B, on top of a 20 m concrete pillar with a 6 m glass skirt at its foot,
# shoving every climber in reach, lasts at least twice as long or the night. And 30-40 climbers add no more than
# 4.5 ms of physics a frame, for whichever bot sees that many.
extends TestLib

const NIGHT := 150.0
const SEEDS: Array[int] = [1, 2, 3]


func _run() -> void:
	var bots := ["a", "b"]
	var seeds := SEEDS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bots = Array(a.trim_prefix("--bot=").split(","))
		elif a.begins_with("--seeds="):
			seeds = []
			for s in a.trim_prefix("--seeds=").split(","):
				seeds.append(int(s))
	for s in seeds:
		var lasted := {}
		for bot in bots:
			lasted[bot] = await night(s, bot)
		if lasted.has("a"):
			check(lasted["a"] < NIGHT, "bot A (stands on the pad), seed %d: goes down (%.0f s)" % [s, lasted["a"]])
		if lasted.has("a") and lasted.has("b"):
			check(lasted["b"] >= minf(lasted["a"] * 2.0, NIGHT), "bot B (skirted pillar, shoving), seed %d: lasts %.0f s, twice bot A's %.0f s or the night" % [s, lasted["b"], lasted["a"]])


## One night on seed `s`: how many seconds the bot's player stood (the whole night if it lasted to dawn).
func night(s: int, bot: String) -> float:
	var main: Node = load("res://game/main.tscn").instantiate()
	var town: CityWorld = main.get_node("City")
	town.run_seed = s
	var clock: RunClock = main.get_node("RunClock")
	clock.durations = {RunClock.DAY: 6.0, RunClock.DUSK: 1.0, RunClock.NIGHT: NIGHT}
	_root.add_child(main)
	await town.ready_to_play
	clock.flood = null # held still: the bots compare where they stand, not how fast the water comes
	clock.night = 2
	clock.running = false # still day while the bot gets ready
	var p: Player = main.get_node("Player")
	p.active = false
	p.global_position = Vector3(0, 2.1, 0) # the run starts out at sea: the pad loads once the player is on it
	await until(60.0, func() -> bool: return town.world.is_area_ready(town.foundation_aabb().grow(8.0), true))
	p.global_position = Vector3(0, 2.1, 0) # again: it may have fallen while the pad loaded
	p.velocity = Vector3.ZERO
	if bot == "b":
		town.world.build_box(Transform3D(Basis(), Vector3(0, 12, 0)), Vector3(1.5, 10, 1.5), Mat.CONCRETE, true) # 20 m up
		skirt(town.world, Vector3(0, 5.0, 0), 1.5, 6.0)
		await settle(town.world)
		p.global_position = Vector3(0, 22.1, 0)
	clock.running = true
	var down := [-1.0]
	var dusk := [0] # the physics frame the night began on (a down skips to dawn before this hears of it)
	p.went_down.connect(func(_p: Player) -> void:
		if down[0] < 0.0:
			down[0] = float(Engine.get_physics_frames() - dusk[0]) / Engine.physics_ticks_per_second if dusk[0] > 0 else 0.0)
	var base := PackedFloat64Array() # the same scene by day, no climbers: what they add is measured against this
	while clock.phase != RunClock.NIGHT:
		await physics_frame
		base.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	dusk[0] = Engine.get_physics_frames()
	var swarm: Swarm = main.get_node("Swarm")
	var shove: Shove = p.get_node(^"Shove")
	var cost := PackedFloat64Array()
	var hp := 100.0
	while clock.phase == RunClock.NIGHT and down[0] < 0.0:
		await physics_frame
		if swarm.alive() >= 30:
			cost.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if bot == "b" and Engine.get_physics_frames() % 30 == 0:
			var k := _nearest(p)
			if k:
				p.look_at_point(k.global_position)
				shove.shove()
		if p.health < hp - 25.0:
			hp = p.health
			print("    %.0f s: health %.0f, %d alive" % [NIGHT - clock.left(), p.health, swarm.alive()])
	var lasted: float = down[0] if down[0] >= 0.0 else NIGHT
	print("  bot %s, seed %d: lasted %.0f s, %d spawned" % [bot, s, lasted, swarm.spawned])
	if cost.is_empty(): # bot A is usually down before a swell has gathered
		print("  bot %s, seed %d: never 30 climbers alive at once; no physics cost measured" % [bot, s])
	else:
		var added := _mean(cost) - _mean(base)
		check(added <= 4.5, "bot %s, seed %d: 30-40 climbers add %.1f ms of physics a frame (%.1f by day, %.1f with them)" % [bot, s, added, _mean(base), _mean(cost)])
	main.queue_free()
	await step(5)
	return lasted


## The living climber nearest the eyes, within a shove's reach.
func _nearest(p: Player) -> Climber:
	var best: Climber = null
	var eye := p.camera.global_position
	for m: Climber in get_nodes_in_group(&"mutant"):
		var d := m.global_position.distance_to(eye)
		if m.mode != Climber.DEAD and d <= Shove.REACH and (best == null or d < best.global_position.distance_to(eye)):
			best = m
	return best


static func _mean(v: PackedFloat64Array) -> float:
	var t := 0.0
	for x in v:
		t += x
	return t / maxf(v.size(), 1.0)
