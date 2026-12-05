# LIMIT=4000 tests/run.sh balance   (whole nights in real time: about 3.5 minutes a night; not in the default run)
# tests/run.sh balance -- --bot=a --seeds=1     (or --bot=b,c)
# The swarm's balance: a perfect thrower with nothing built loses the Core before dawn; a small tower of traps, with no
# throw at all, holds it at least 2.5 times as long on the same seed. Whether a modest tower should win the whole night
# is a playtest question. Bot C, the same tower with elements (a charged steel floor and a chiller), lasts the night and
# lets at least 30% fewer climbers reach the Core than bot B. And 40 climbers add no more than 4.5 ms of physics a frame.
extends TestLib

const NIGHT := 180.0
const SEEDS: Array[int] = [1, 2, 3]

var main: Node
var town: CityWorld
var core: TowerCore
var reached := {} ## bot -> how many climbers got within the Core's ROOM, this seed


func _run() -> void:
	var bots := ["a", "b", "c"]
	var seeds := SEEDS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot="):
			bots = Array(a.trim_prefix("--bot=").split(","))
		elif a.begins_with("--seeds="):
			seeds = []
			for s in a.trim_prefix("--seeds=").split(","):
				seeds.append(int(s))
	var bitten := {"b": 0, "c": 0}
	for s in seeds:
		var lasted := {}
		for bot in bots:
			lasted[bot] = await night(s, bot)
		if lasted.has("a"):
			check(lasted["a"] < NIGHT, "bot A (throws every 2 s, builds nothing), seed %d: the Core is lost (%.0f s)" % [s, lasted["a"]])
		if lasted.has("a") and lasted.has("b"):
			check(lasted["b"] >= minf(lasted["a"] * 2.5, NIGHT), "bot B (glass, springs, flames, no throws), seed %d: holds %.0f s, 2.5 times bot A's %.0f s or the night" % [s, lasted["b"], lasted["a"]])
		if lasted.has("c"):
			check(lasted["c"] >= NIGHT, "bot C (bot B's tower, a charged steel floor and a chiller), seed %d: holds the night (%.0f s)" % [s, lasted["c"]])
		for bot in ["b", "c"]:
			bitten[bot] += reached.get(bot, 0) if lasted.has(bot) else 0
	if "b" in bots and "c" in bots: # a few biters decide a night: the seeds together, not one by one
		check(bitten["c"] <= bitten["b"] * 0.7, "bot C lets %d climbers bite the Core over the seeds, at least 30%% fewer than bot B's %d" % [bitten["c"], bitten["b"]])


## One night on seed `s`: how many seconds the Core stood (the whole night if it lasted to dawn).
func night(s: int, bot: String) -> float:
	main = load("res://game/main.tscn").instantiate()
	town = main.get_node("City")
	town.run_seed = s
	(main.get_node("RunClock") as RunClock).durations = {RunClock.DAY: 6.0, RunClock.DUSK: 1.0, RunClock.NIGHT: NIGHT}
	_root.add_child(main)
	await town.ready_to_play
	var p: Player = main.get_node("Player")
	p.remove_from_group(&"player") # the bots are not bodies: only the Core draws the swarm
	p.active = false
	p.global_position = Vector3(0, 40, 0)
	core = main.core
	core.freeze = true
	core.global_position = Vector3(0, 9.6, 0) # up out of the way before the pillar is built under it
	town.world.build_box(Transform3D(Basis(), Vector3(0, 5.5, 0)), Vector3(1.5, 3.5, 1.5), Mat.CONCRETE, true) # a 7 m pillar
	if bot == "b" or bot == "c":
		await _traps()
	if bot == "c":
		await _elements()
	await settle(town.world)
	check(not core._lost, "seed %d: the Core starts the night standing" % s)
	var clock: RunClock = main.get_node("RunClock")
	var base := PackedFloat64Array() # the same scene by day, no climbers: what they add is measured against this
	while clock.phase != RunClock.NIGHT:
		await physics_frame
		base.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var throw_at := 0.0
	var cost := PackedFloat64Array()
	var states := PackedFloat64Array() # of that, the body states
	var hp := TowerCore.HEALTH
	var at_core := {}
	while clock.phase != RunClock.DAWN and core.health > 0.0:
		await physics_frame
		for m in core._biters: # those that bit it this frame
			at_core[m] = true
		var swarm: Swarm = main.get_node("Swarm")
		if swarm.alive() >= 36:
			cost.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			states.append(ChemBody.last_usec / 1000.0)
		if bot == "a" and Time.get_ticks_msec() / 1000.0 > throw_at:
			throw_at = Time.get_ticks_msec() / 1000.0 + 2.0
			_throw()
		if bot == "none" and Engine.get_physics_frames() % 600 == 0:
			var modes := {}
			var near := 0
			for m in get_nodes_in_group(&"mutant"):
				modes[m.mode] = modes.get(m.mode, 0) + 1
				near += 1 if m.global_position.distance_to(core.global_position) < 6.0 else 0
			print("    %.0f s: %d alive, modes %s, %d within 6 m, Core %.0f" % [NIGHT - clock.left(), swarm.alive(), modes, near, core.health])
			var all := get_nodes_in_group(&"mutant")
			all.sort_custom(func(x, y): return x.global_position.distance_to(core.global_position) < y.global_position.distance_to(core.global_position))
			for m in all.slice(0, 3):
				print("      at %s (%.2f m), n %s, target %s" % [(m.global_position - core.global_position).snappedf(0.01), m.global_position.distance_to(core.global_position), m.normal.snappedf(0.01), m.target])
		if core.health < hp - 30.0:
			hp = core.health
			print("    %.0f s: Core at %.0f, %d alive" % [NIGHT - clock.left(), core.health, swarm.alive()])
	var lasted := NIGHT - clock.left() if core.health <= 0.0 else NIGHT
	reached[bot] = at_core.size()
	print("  bot %s, seed %d: lasted %.0f s, %d climbers reached the Core, Core at %.0f" % [bot, s, lasted, at_core.size(), core.health])
	if not cost.is_empty() and not base.is_empty() and bot != "a":
		print("  bot %s: 36-40 climbers in a burning, charged tower: %.1f ms of physics a frame (%.1f by day)" % [bot, _mean(cost), _mean(base)])
	if not cost.is_empty() and not base.is_empty() and bot == "a": # the climbers alone; a tower's fires and charge are the benchmark's
		var added := _mean(cost) - _mean(base)
		check(added <= 4.5, "seed %d: 36-40 climbers add %.1f ms of physics a frame (%.1f by day, %.1f with them; %.2f of it their states)" % [s, added, _mean(base), _mean(cost), _mean(states)])
	main.queue_free()
	await step(5)
	return lasted


static func _mean(v: PackedFloat64Array) -> float:
	var t := 0.0
	for x in v:
		t += x
	return t / maxf(v.size(), 1.0)


## A perfect hand: the climber nearest the Core, out to sea at 14 m/s.
func _throw() -> void:
	var best: Climber = null
	for m in get_nodes_in_group(&"mutant"):
		var k := m as Climber
		if k.mode == Climber.DEAD or k.global_position.distance_to(core.global_position) > 14.0:
			continue
		if best == null or k.global_position.distance_to(core.global_position) < best.global_position.distance_to(core.global_position):
			best = k
	if best == null:
		return
	var out := best.global_position - core.global_position
	out.y = 0.0
	best.knock()
	best.linear_velocity = (out.normalized() + Vector3.UP * 0.4).normalized() * 14.0


## Bot B's tower: a glass skirt round the pillar, two springs on trigger plates at its foot, a timber ring round it with
## two flame emitters along it.
func _traps() -> void:
	skirt(town.world, Vector3(0, 5.0, 0), 1.5, 2.0)
	town.world.build_box(Transform3D(Basis(), Vector3(0, 2.25, 0)), Vector3(3.5, 0.25, 3.5), Mat.TIMBER, true)
	town.world.dig_box(Transform3D(Basis(), Vector3(0, 2.25, 0)), Vector3(2.5, 0.3, 2.5), 250, true)
	for side in [-1.0, 1.0]:
		var spring: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
		town.parts.add_child(spring)
		spring.global_position = Vector3(side * 2.0, 2.3, side * 2.0)
		var plate: RigidBody3D = DeviceTable.scene(&"trigger").instantiate()
		town.parts.add_child(plate)
		plate.global_position = Vector3(side * 2.0, 2.15, side * 2.0 - side * 1.1)
		await step(2)
		town.bonds.bond(spring, plate)
		town.bonds.set_anchored(plate, true)
		var t := DeviceTable.device(plate) as TkTrigger
		t.group = &"mutant"
		t.sense = TkTrigger.Sense.PROXIMITY
		t.radius = 2.5
		var flame: RigidBody3D = DeviceTable.scene(&"flame").instantiate()
		town.parts.add_child(flame)
		flame.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0 if side > 0 else -PI / 2.0), Vector3(side * 3.2, 2.85, -side * 2.6))
		town.bonds.set_anchored(flame, true)
		var f := DeviceTable.device(flame)
		f.active = true
		f.durability = 0.0 # a whole night: the test is about the tower, not about wear


## Bot C's elements, on bot B's tower: a steel floor round the timber ring that a shock emitter keeps charged (climbers
## come out of the flood wet, and charge stuns a wet climber), and a chiller on the pillar's face (frost is slick, and
## a climber frozen through is a statue that a fall breaks).
func _elements() -> void:
	town.world.build_box(Transform3D(Basis(), Vector3(0, 2.25, 0)), Vector3(5.5, 0.25, 5.5), Mat.STEEL, true)
	town.world.dig_box(Transform3D(Basis(), Vector3(0, 2.25, 0)), Vector3(3.5, 0.3, 3.5), 250, true)
	await settle(town.world)
	for at: Vector3 in [Vector3(4.5, 2.85, 0), Vector3(-4.5, 2.85, 0)]:
		var shock: RigidBody3D = DeviceTable.scene(&"shock").instantiate()
		town.parts.add_child(shock)
		shock.global_position = at
		town.bonds.set_anchored(shock, true)
		var d := DeviceTable.device(shock)
		d.active = true
		d.durability = 0.0
	var chiller: RigidBody3D = DeviceTable.scene(&"chiller").instantiate()
	town.parts.add_child(chiller)
	chiller.global_transform = Transform3D(Basis.looking_at(Vector3(0, 7, 0) - Vector3(0, 8, 4.5)), Vector3(0, 8, 4.5)) # high on the pillar, off the charged floor
	town.bonds.set_anchored(chiller, true)
	var c := DeviceTable.device(chiller)
	c.active = true
	c.durability = 0.0
