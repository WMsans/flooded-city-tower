# LIMIT=4000 tests/run.sh balance   (whole runs in real time, up to 15 minutes a bot; not in the default run)
# tests/run.sh balance -- --bots=idle,raft --seeds=1 --nights=2
# One bot per way of surviving, five nights each on the real city with the flood rising, playing by intent and aim with
# the sprayer: siphon to restock, spray at what comes, tap for the close blast.
#   idle     stands on the wreck and does nothing: the control
#   ruin     claims the tallest ruin by the start and holds it all run
#   raft     lives on the wreck, spraying the shards it can siphon onto its deck
#   migrate  moves each day to a perch just over that night's water
# Travel is teleported with the clock held, and pickups and landmarks are left alone: the bots measure holding a place,
# not getting to it. Each run ends, by death or rescue; doing nothing does not see it out; the ruin lasts at least twice
# as long as doing nothing, or the whole first night; the raft and migrate bots' spray knocks climbers off (their survival
# is only seconds past idle's, too close to assert); and 30-40 climbers add no more than 4.5 ms of physics a frame.
extends TestLib

const DAY := 30.0
const DUSK := 5.0
const NIGHT := 150.0
const BOTS: Array[String] = ["idle", "ruin", "raft", "migrate"]
const HZ := 60.0
const TURN := 8.0 ## rad/s a bot turns its head at: it aims well, not instantly
const RANGE := 14.0 ## metres it shoots from
const CLOSE := 1.8 ## metres it taps the close blast at
const SPEED := 26.0 ## the stream's, for leading a shot
const DROP := 7.0 ## half its gravity
const KNOCKS := 5 ## climbers knocked loose: a working sprayer manages dozens in a night's first half minute, a dead one none

var main: Node
var town: CityWorld
var p: Player
var clock: RunClock
var bot := ""
var frame := 0
var perch := Vector3.ZERO


func _run() -> void:
	var bots := BOTS.duplicate()
	var seeds: Array[int] = [7]
	var nights := RunClock.NIGHTS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bots="):
			bots.assign(Array(a.trim_prefix("--bots=").split(",")))
		elif a.begins_with("--seeds="):
			seeds.assign(Array(a.trim_prefix("--seeds=").split(",")).map(func(v: String) -> int: return int(v)))
		elif a.begins_with("--nights="):
			nights = int(a.trim_prefix("--nights="))
	for s in seeds:
		var lasted := {}
		for b: String in bots:
			var r := await run(s, b, nights)
			lasted[b] = r.seconds
			print("RESULT seed %d %-8s %s: %.0f s of night; %s; %d knocks, %d kills" % [s, b, r.end, r.seconds, ", ".join(r.log), r.knocks, r.kills])
			check(r.end != "stuck", "seed %d, %s: the run ends (%s)" % [s, b, r.end])
			if r.added > -INF:
				check(r.added <= 4.5, "seed %d, %s: 30-40 climbers add %.1f ms of physics a frame" % [s, b, r.added])
			if b == "idle" and nights == RunClock.NIGHTS:
				check(r.end == "died", "seed %d: doing nothing does not see the run out" % s)
			elif b == "raft" or b == "migrate":
				check(r.knocks >= KNOCKS, "seed %d, %s: the spray knocks %d climbers off" % [s, b, r.knocks])
			elif b == "ruin" and lasted.has("idle"):
				check(r.seconds >= minf(lasted["idle"] * 2.0, NIGHT), "seed %d, %s: lasts %.0f s, twice doing nothing's %.0f s or a night" % [s, b, r.seconds, lasted["idle"]])


## One run of `nights` nights on seed `s`: {end: "won"|"died"|"held"|"stuck", seconds of night lived, log, added ms of
## physics at worst (-INF when never 30 climbers), knocks, kills}.
func run(s: int, which: String, nights: int) -> Dictionary:
	bot = which
	main = load("res://game/main.tscn").instantiate()
	town = main.get_node("City")
	town.run_seed = s
	clock = main.get_node("RunClock")
	clock.durations = {RunClock.DAY: DAY, RunClock.DUSK: DUSK, RunClock.NIGHT: NIGHT}
	p = main.get_node("Player")
	p.is_local = false
	_root.add_child(main)
	var out := {"end": "stuck", "seconds": 0.0, "log": PackedStringArray(), "added": -INF, "knocks": 0, "kills": 0}
	if not await until(90.0, func() -> bool: return main.wreck != null):
		main.queue_free()
		return out
	var swarm: Swarm = main.get_node("Swarm")
	town.child_entered_tree.connect(func(n: Node) -> void:
		if n is Mutant:
			(n as Mutant).died.connect(func(_m: Mutant) -> void: out.kills += 1))
	perch = p.global_position
	var seen := -1
	var base := PackedFloat64Array() # this night's place at dusk, no climbers: what they add is measured against it
	var cost := PackedFloat64Array()
	var hp := 100.0
	var wall := Time.get_ticks_msec() + int(nights * (DAY + DUSK + NIGHT) * 1000.0) + 600000
	while not main.state.over and Time.get_ticks_msec() < wall:
		if clock.phase != seen:
			seen = clock.phase
			if seen == RunClock.DAY:
				if clock.night > 1:
					out.log.append("night %d lived, hp %.0f" % [clock.night - 1, p.health])
					print("  %s: %s" % [bot, out.log[-1]])
				if clock.night > nights:
					out.end = "held"
					break
				await travel()
				if not cost.is_empty():
					out.added = maxf(out.added, _mean(cost) - _mean(base))
				base.clear()
				cost.clear()
			elif seen == RunClock.NIGHT:
				print("  %s: night %d, %s, flood %.0f, at %s, hp %.0f, tank %d" % [bot, clock.night, main.get_node("Weather").tonight, town.flood.level, p.global_position.round(), p.health, p.sprayer.active_chamber().amount])
		await physics_frame
		frame += 1
		if p.state == Player.DEAD:
			break
		if clock.phase == RunClock.NIGHT:
			out.seconds += 1.0 / HZ
		if clock.phase == RunClock.DUSK:
			base.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		elif clock.phase == RunClock.NIGHT and frame % 10 == 0 and swarm.alive() >= 30:
			cost.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if p.health < hp - 20.0:
			hp = p.health
			print("    %s: %.0f s into night %d, health %.0f, %d alive, at %s, state %d" % [bot, NIGHT - clock.left(), clock.night, p.health, swarm.alive(), p.global_position.round(), p.state])
		if bot != "idle":
			act()
		for m: Mutant in get_nodes_in_group(&"mutant"): # the sprayer's knocks: dawn's retreat knocks all of them too
			var down := not m.fleeing and m._loose > Mutant.KNOCKED - 0.05
			if down and not m.get_meta(&"down", false):
				out.knocks += 1
			m.set_meta(&"down", down)
	if not cost.is_empty():
		out.added = maxf(out.added, _mean(cost) - _mean(base))
	if main.state.over:
		out.end = "died" if p.state == Player.DEAD else "won"
	if out.end == "died":
		out.log.append("died %.0f s into the %s of night %d" % [(DAY if clock.phase == RunClock.DAY else (DUSK if clock.phase == RunClock.DUSK else NIGHT)) - clock.left(), ["day", "dusk", "night", "dawn"][clock.phase], clock.night])
	main.queue_free()
	await step(10)
	return out


# ---- where ----

## By day, the clock held: where each way of surviving goes.
func travel() -> void:
	match bot:
		"ruin":
			await fill_up()
			if clock.night == 1:
				perch = roof(&"ruin_cluster", town.flood.level + 2.0, INF, p.global_position)
			await move_to(perch)
		"migrate":
			await fill_up()
			var water := town.flood.level + clock.rise() # the night's water at its highest
			perch = roof(&"", water + 1.0, water + 9.0, p.global_position)
			await move_to(perch)


## Down to the open sea off the start with the clock held, until the tank is full of it.
func fill_up() -> void:
	var tank := p.sprayer.active_chamber()
	if not tank.empty() and tank.material != Mat.WATER:
		p.sprayer.vent()
	await move_to(Vector3(main._start_at.x + 8.0, town.flood.level - 1.0, main._start_at.z))
	clock.running = false
	for i in int(20.0 * HZ):
		if tank.amount >= Chamber.CAPACITY:
			break
		var sea := p.global_position + Vector3.FORWARD * 1.5
		sea.y = town.flood.level
		p.intent.siphon = _aim(sea)
		await physics_frame
	p.intent.siphon = false
	check(tank.amount >= Chamber.CAPACITY, "%s: fills up from the sea (%d)" % [bot, tank.amount])


func move_to(at: Vector3) -> void:
	clock.running = false
	p.active = false
	p.global_position = at + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	var ready := await until(90.0, func() -> bool: return town.world.is_area_ready(AABB(at - Vector3(8, 6, 8), Vector3(16, 12, 16)), true))
	check(ready, "%s: the ground at %s loads" % [bot, at.round()])
	await step(30)
	p.global_position = at + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	p.active = true
	clock.running = true


## A flat top with headroom between `low` and `high` in the nearest place of `kind` (&"" for any) that has one, the
## highest there with no `high`. `from` when there is none.
func roof(kind: StringName, low: float, high: float, from: Vector3) -> Vector3:
	var g := town.generator
	var pois := g.get_pois().filter(func(q: Dictionary) -> bool: return q.kind != &"skyline" and (kind == &"" or q.kind == kind))
	var near := func(q: Dictionary) -> float:
		var box: AABB = q.aabb
		return from.distance_to(from.clamp(box.position, box.end))
	pois.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return near.call(a) < near.call(b))
	for q: Dictionary in pois:
		var box: AABB = q.aabb
		var best := Vector3.INF
		var x := box.position.x + 3.0
		while x < box.end.x:
			var z := box.position.z + 3.0
			while z < box.end.z:
				var top := minf(box.end.y, high) + 0.5
				if high < INF and g.is_solid(Vector3(x, high + 2.0, z)):
					z += 5.0
					continue
				var y := top
				while y > low and not g.is_solid(Vector3(x, y, z)):
					y -= 0.5
				var at := Vector3(x, y + 0.5, z)
				if y > low and y < top and _flat(g, at):
					if best == Vector3.INF or (high == INF and at.y > best.y) or (high < INF and at.distance_to(from) < best.distance_to(from)):
						best = at
				z += 5.0
			x += 5.0
		if best != Vector3.INF:
			return best
	return from


static func _flat(g: CityTerrainGenerator, at: Vector3) -> bool:
	for o: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3.ZERO]:
		if not g.is_solid(at + o + Vector3.DOWN) or g.is_solid(at + o + Vector3.UP * 0.5) or g.is_solid(at + o + Vector3.UP * 2.0):
			return false
	return true


# ---- one frame of play ----

func act() -> void:
	p.intent = {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": false, "spray": false}
	if bot == "raft" and _aboard():
		return # it was swimming or at the edge: getting back first
	var chamber := p.sprayer.active_chamber()
	var foe := _nearest()
	if foe != null and not chamber.empty():
		var d := p.camera.global_position.distance_to(foe.global_position)
		var t := d / SPEED
		var on := _aim(foe.global_position + foe.linear_velocity * t + Vector3.UP * DROP * t * t)
		# a press shorter than the sprayer's TAP: a blast with something in reach, else a shot or two. A tank is 60.
		p.intent.spray = frame % 20 < 5 and (on or d < CLOSE)
		return
	if bot == "raft" and clock.phase == RunClock.DAY and _grow(chamber):
		return
	if chamber.amount < Chamber.CAPACITY:
		var at := _source(chamber)
		if at != Vector3.INF and _aim(at):
			p.intent.siphon = true


## The nearest mutant in range that a shot would reach.
func _nearest() -> Mutant:
	var eye := p.camera.global_position
	var best: Mutant = null
	var d := RANGE
	for m: Mutant in get_nodes_in_group(&"mutant"):
		var e := eye.distance_to(m.global_position)
		if m.mode != Mutant.DEAD and e < d and town.flood.depth_at(m.global_position) < 0.3 and _clear(eye, m.global_position):
			best = m
			d = e
	return best


func _clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Turns toward `at` at TURN, and says whether it is on it.
func _aim(at: Vector3) -> bool:
	var d := at - p.camera.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	p.rotation.y += clampf(wrapf(yaw - p.rotation.y, -PI, PI), -TURN / HZ, TURN / HZ)
	p.camera.rotation.x = move_toward(p.camera.rotation.x, pitch, TURN / HZ)
	return absf(wrapf(yaw - p.rotation.y, -PI, PI)) < 0.05 and absf(pitch - p.camera.rotation.x) < 0.05


## Somewhere to siphon from: a shard in reach, open water in reach, or the ground underfoot. INF when there is none.
func _source(chamber: Chamber) -> Vector3:
	var eye := p.camera.global_position
	var reach: float = SiphonSprayer.REACH[p.sprayer.pressure - 1] - 0.2
	for piece: RigidBody3D in town.debris.get_children():
		if not piece.is_queued_for_deletion() and chamber.accepts(int(piece.get_meta(&"material_id", -1))) \
				and eye.distance_to(piece.global_position) < reach and _clear(eye, piece.global_position):
			return piece.global_position
	if chamber.accepts(Mat.WATER):
		for i in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
			for out: float in [2.0, 3.0]:
				var at := p.global_position + way * out
				at.y = town.flood.level - 0.05
				if eye.distance_to(at) < reach and _clear(eye, at) and town.world.get_density(at) <= 0.5:
					return at
	if p.floor_collider() == town.world:
		var under := p.global_position + p.global_basis.z * -0.8
		var hit := town.world.raycast(under + Vector3.UP, Vector3.DOWN, 2.0)
		if not hit.is_empty() and chamber.accepts(hit.material) \
				and town.world.material_set.materials[hit.material].hardness <= p.sprayer.pressure:
			return hit.position
	return Vector3.INF


## The raft bot's day: shards of what floats go from the tank onto the deck. Whether it is busy with that.
func _grow(chamber: Chamber) -> bool:
	if clock.phase_progress() > 0.6: # the rest of the day is for filling up for the night
		return false
	var deck := _deck()
	if deck == null:
		return false
	var wanted := func(piece: RigidBody3D) -> bool:
		return not piece.is_queued_for_deletion() and int(piece.get_meta(&"material_id", -1)) in SiphonSprayer.BUOYANT_RAFT_MATS \
				and p.camera.global_position.distance_to(piece.global_position) < 3.8
	var shards := town.debris.get_children().filter(wanted)
	if chamber.material == Mat.WATER and not shards.is_empty():
		p.sprayer.vent()
		return true
	if not shards.is_empty() and chamber.accepts(shards[0].get_meta(&"material_id")):
		if _aim(shards[0].global_position):
			p.intent.siphon = true
		return true
	if chamber.material in SiphonSprayer.BUOYANT_RAFT_MATS:
		var at := _deck_centre(deck) + deck.global_basis.x * 1.0
		if _aim(at):
			p.intent.spray = frame % 30 < 12 # longer than a tap: a stream, not a blast
		return true
	return false


func _deck() -> RigidBody3D:
	return main.wreck if is_instance_valid(main.wreck) and not main.wreck.is_queued_for_deletion() else null


func _deck_centre(deck: RigidBody3D) -> Vector3:
	var mesh := deck.get_node(^"VoxelMesh") as MeshInstance3D
	var box := deck.global_transform * mesh.get_aabb()
	return Vector3(box.get_center().x, box.end.y, box.get_center().z)


## The raft bot goes back to the middle of its deck when it is in the water or near the edge. Whether it is going.
func _aboard() -> bool:
	var deck := _deck()
	if deck == null:
		return false
	var to := _deck_centre(deck) - p.global_position
	to.y = 0.0
	if to.length() < (1.2 if p.state == Player.WALK else 0.3):
		return false
	p.rotation.y = atan2(-to.x, -to.z)
	p.intent.move = Vector2(0, -1)
	p.intent.jump = p.state != Player.WALK and frame % 20 < 10
	return true


static func _mean(v: PackedFloat64Array) -> float:
	var t := 0.0
	for x in v:
		t += x
	return t / maxf(v.size(), 1.0)
