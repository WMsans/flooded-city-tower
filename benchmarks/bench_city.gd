extends SceneTree
## The performance gate: the city at 1080p, bare and under a night's load, in a real window.
##   godot --path . --script benchmarks/bench_city.gd [-- --seed=7 --frames=240 --load-only --only=flight --shadow=160 --far=2 --view=128]
## The load is a night with a thunder and wind storm blowing, a 120 m3 timber raft (the largest the sprayer grows) and
## 32 hazard zones on the water round it, kept up. Then 60 climbers join. VSync off, dynamic resolution on.
## Four costs are also taken alone: the storm against the same view by day, MAX_BODIES fragment bodies afloat, the
## dry run of a chewer's bite it refuses under 216 m3 of concrete, and 40 climbers coming up a 200 m wall, past the
## player's collision, each carrying its own (Mutant's anchor).
## Writes benchmarks/results/city_<time>.json, the machine it ran on with it, and prints one line a row.

const TARGET := 16.7
const RAFT := Vector3(5, 1, 3) ## half extents: 10 x 2 x 6 m
const RAFT_AT := Vector3(22, 0.5, 0) ## open water east of the foundation
const DECK_EYE := Vector3(36, 6, 12)

var city: CityWorld
var main: Node
var player: Player
var rows := {}
var frames := 240
var only := ""
var raft: RigidBody3D
var _zones := false


func _initialize() -> void:
	var run_seed := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			run_seed = int(a.trim_prefix("--seed="))
		elif a.begins_with("--frames="):
			frames = int(a.trim_prefix("--frames="))
	var opt := {}
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	only = opt.get("--only", "")
	DisplayServer.window_set_size(Vector2i(1280, 720) if opt.has("--small") else Vector2i(1920, 1080)) # a window manager may clamp it: the size used is reported
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var t0 := Time.get_ticks_msec()
	main = load("res://game/main.tscn").instantiate()
	city = main.get_node("City")
	city.run_seed = run_seed
	player = main.get_node("Player")
	if opt.has("--far"):
		city.get_node("World").far_levels = int(opt["--far"])
	if opt.has("--shadow"):
		city.get_node("Sun").directional_shadow_max_distance = float(opt["--shadow"])
	if opt.has("--view"):
		player.get_node("Viewer").view_distance = float(opt["--view"])
	if opt.has("--mode"):
		city.get_node("Sun").directional_shadow_mode = int(opt["--mode"])
	if opt.has("--nossao"):
		city.get_node("WorldEnvironment").environment.ssao_enabled = false
	if opt.has("--nowater"):
		city.get_node("Flood").visible = false
	if opt.has("--ssr"):
		city.get_node("Flood").material.set_shader_parameter(&"ssr_steps", int(opt["--ssr"]))
	if opt.has("--noflames"):
		main.get_node("Flames").queue_free()
	if opt.has("--glow"):
		city.get_node("WorldEnvironment").environment.glow_enabled = false
	root.add_child(main)
	if opt.has("--drs"):
		city.get_node("DynamicResolution").target_fps = float(opt["--drs"])
	if opt.has("--noworld"):
		city.get_node("World").visible = false
	if opt.has("--noshadow"):
		city.get_node("Sun").shadow_enabled = false
	if opt.has("--nocomp"):
		city.get_node("WorldEnvironment").compositor = null
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	while not player.active:
		await process_frame
	var load_ms := Time.get_ticks_msec() - t0
	player.active = false
	await settle()
	main.get_node("RunClock").running = false # the bench sets the hour itself
	rows["machine"] = {"os": OS.get_name(), "cpu": OS.get_processor_name(), "gpu": RenderingServer.get_video_adapter_name(), "godot": Engine.get_version_info().string}
	print(rows["machine"])
	print("load %d ms to playable, %d ms to quiet, window %s" % [load_ms, Time.get_ticks_msec() - t0, DisplayServer.window_get_size()])
	rows["load"] = {"playable_ms": load_ms, "quiet_ms": Time.get_ticks_msec() - t0, "window": str(DisplayServer.window_get_size())}
	if not "--load-only" in OS.get_cmdline_user_args():
		await all_views("bare")
	await add_load()
	await all_views("load")
	await storm_cost()
	if not "--no-climbers" in OS.get_cmdline_user_args():
		await add_climbers()
		await all_views("climbers")
		for m in get_nodes_in_group(&"mutant"):
			m.queue_free()
	await bodies_cost()
	await chew_cost()
	if not "--no-climbers" in OS.get_cmdline_user_args():
		await perch_cost()
	var worst := 0.0
	for k: String in rows:
		worst = maxf(worst, rows[k].get("p99", 0.0))
	print("worst p99 %.1f ms, target %.1f: %s" % [worst, TARGET, "met" if worst <= TARGET else "MISSED"])
	var f := FileAccess.open("res://benchmarks/results/city_%s.json" % Time.get_datetime_string_from_system().replace(":", "-"), FileAccess.WRITE)
	f.store_string(JSON.stringify(rows, "\t"))
	quit()


func settle() -> void:
	var quiet := 0
	var until := Time.get_ticks_msec() + 60000
	while quiet < 30 and Time.get_ticks_msec() < until:
		quiet = quiet + 1 if city.world.get_pending_count() == 0 else 0
		await process_frame


func _first_poi(kind: StringName) -> Dictionary:
	for p: Dictionary in city.generator.get_pois():
		if p.kind == kind:
			return p
	return {}


func all_views(tag: String) -> void:
	var eye := Vector3(0, 4.0, 0) if tag == "bare" else Vector3(0, 4.0, 12.0)
	if tag != "bare" and is_instance_valid(raft):
		await view("%s raft" % tag, DECK_EYE, raft.global_position)
	for kind: StringName in [&"island", &"ship", &"wall", &"floating_island", &"spire"]:
		var p := _first_poi(kind)
		if not p.is_empty():
			var at: Vector3 = (p.aabb as AABB).get_center()
			await view("%s %s" % [tag, kind], eye, at)
	var isl := _first_poi(&"island")
	if not isl.is_empty():
		var ib: AABB = isl.aabb
		await moving("%s island pan" % tag, 8.0, func(s: float) -> Array:
			var from := Vector3(ib.get_center().x, ib.end.y + 4.0, ib.get_center().z)
			return [from, from + Vector3(cos(s * 0.8), -0.25, sin(s * 0.8))])
	var ship := _first_poi(&"ship")
	if not ship.is_empty():
		var sb: AABB = ship.aabb
		await moving("%s ship flyby" % tag, 12.0, func(s: float) -> Array:
			var a := s * 0.45 / 4.0 # the city is 4x (WORLD_SCALE): 4x the orbit, the same camera speed
			var c := sb.get_center()
			return [c + Vector3(cos(a) * 128.0, 56.0, sin(a) * 128.0), c])
	var fl := _first_poi(&"floating_island")
	if not fl.is_empty():
		var fb: AABB = fl.aabb
		await moving("%s sky orbit" % tag, 12.0, func(s: float) -> Array:
			var a := s * 0.4 / 4.0
			var c := fb.get_center()
			return [c + Vector3(cos(a) * 144.0, 40.0, sin(a) * 144.0), c])
	var spire := _first_poi(&"spire")
	var look_at: Vector3 = (spire.aabb as AABB).get_center() if not spire.is_empty() else Vector3(0, 25, 0)
	await moving("%s flight" % tag, 30.0, func(s: float) -> Array:
		var a := s * 12.0 / 380.0
		return [Vector3(cos(a) * 380.0, 160.0, sin(a) * 380.0), look_at])


func look(from: Vector3, at: Vector3) -> void:
	if "--still=1" in OS.get_cmdline_user_args(): # the camera moves, the viewer does not: nothing streams
		player.camera.top_level = true
		player.camera.global_position = from
	else:
		player.global_position = from
	player.camera.look_at(at)


func view(tag: String, from: Vector3, at: Vector3) -> void:
	if only and not only in tag:
		return
	look(from, at)
	await settle()
	for i in 120: # dynamic resolution finds its scale
		await process_frame
	await measure(tag, frames, func(_s: float) -> void: pass)


func moving(tag: String, seconds: float, path: Callable) -> void:
	if only and not only in tag:
		return
	var p: Array = path.call(0.0)
	look(p[0], p[1])
	await settle()
	for i in 120:
		await process_frame
	var start := Time.get_ticks_msec()
	await measure(tag, -1, func(_s: float) -> void:
		var q: Array = path.call((Time.get_ticks_msec() - start) / 1000.0)
		look(q[0], q[1]), seconds)


## Frame times over n frames, or over `seconds`, with the render scale and the chemistry ticks seen meanwhile.
func measure(tag: String, n: int, each: Callable, seconds := 0.0) -> void:
	var times := PackedFloat64Array()
	var physics := PackedFloat64Array()
	var ticks := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var process := PackedFloat64Array()
	var scale := 1.0
	var scales := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var last := start
	while (n > 0 and times.size() < n) or (n < 0 and Time.get_ticks_usec() - start < seconds * 1e6):
		each.call(0.0)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		player.health = 100.0 # the climbers bite: the bench does not die
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		scale = minf(scale, root.get_viewport().scaling_3d_scale)
		scales.append(root.get_viewport().scaling_3d_scale)
		ticks.append(city.world.get_stats().get("chem_tick_ms", 0.0))
	var row := {"p50": percentile(times, 50), "p99": percentile(times, 99), "max": percentile(times, 100), "scale": scale, "scale_p50": percentile(scales, 50),
		"tick_p95": percentile(ticks, 95), "gpu_p50": percentile(gpu, 50), "gpu_p99": percentile(gpu, 99),
		"cpu_p50": percentile(cpu, 50), "cpu_p99": percentile(cpu, 99), "process_p50": percentile(process, 50), "process_p99": percentile(process, 99),
		"physics_p50": percentile(physics, 50), "physics_p99": percentile(physics, 99)}
	rows[tag] = row
	print("%-24s p50 %5.1f  p99 %5.1f  max %5.1f  scale %.2f (p50 %.2f)  tick p95 %4.1f  physics %.1f/%.1f  gpu %.1f/%.1f  cpu %.1f/%.1f" %
		[tag, row.p50, row.p99, row.max, row.scale, row.scale_p50, row.tick_p95, row.physics_p50, row.physics_p99, row.gpu_p50, row.gpu_p99, row.cpu_p50, row.cpu_p99])


func percentile(samples: PackedFloat64Array, p: float) -> float:
	var s := samples.duplicate()
	s.sort()
	return s[clampi(int(round(p / 100.0 * (s.size() - 1))), 0, s.size() - 1)]


## The night's load: the storm, the largest raft and every hazard zone.
func add_load() -> void:
	var w := city.world
	await loaded(Vector3(0, 4, 12), RAFT_AT)
	var xf := Transform3D(Basis(), RAFT_AT)
	w.build_box(xf, RAFT, Mat.TIMBER, true)
	await settle()
	raft = city.bodies.tear_box(xf, RAFT + Vector3.ONE * 0.05, 250)
	_keep_zones()
	storm(true)
	await settle()
	print("raft %.0f m3, %d zones, storm %s" % [city.bodies.fragment_of(raft).get_volume(), city.hazards.zones.size(), main.get_node("Weather").tonight])
	rows["setup"] = {"raft_m3": city.bodies.fragment_of(raft).get_volume(), "zones": city.hazards.zones.size()}


## The player at `from`, once the ground round `at` is there to build on.
func loaded(from: Vector3, at: Vector3) -> void:
	look(from, at)
	while not city.world.is_area_ready(AABB(at - Vector3(8, 6, 8), Vector3(16, 12, 16)), true):
		await process_frame
	await settle()


## A view held for 8 s: the physics monitor moves about once a second.
func steady(tag: String, from: Vector3, at: Vector3) -> void:
	look(from, at)
	await settle()
	await create_timer(3.0).timeout
	await measure(tag, -1, func(_s: float) -> void: pass, 8.0)


## Night with thunder and wind blowing, or a clear day.
func storm(on: bool) -> void:
	var clock: RunClock = main.get_node("RunClock")
	var weather: Weather = main.get_node("Weather")
	var fronts: Array[StringName] = []
	if on:
		fronts = [&"thunder", &"wind"]
	clock.set_phase_progress(RunClock.NIGHT if on else RunClock.DAY, 0.3, true) # silently: no rise, no swarm
	weather.tonight = fronts


## Slicks (alight), shock rings, scalding and chilled water, 32 round the raft, renewed before the shortest fades.
func _keep_zones() -> void:
	_zones = true
	var kinds: Array = [[Mat.FUEL, {"fire_strength": 1.0}], [Mat.WATER, {"charge": 1.0}],
		[Mat.WATER, {"temperature": 90.0}], [Mat.WATER, {"frost": 1.0}]]
	while _zones:
		for i in FloodHazards.MAX_ZONES:
			var a := TAU * i / FloodHazards.MAX_ZONES
			var k: Array = kinds[i % kinds.size()]
			city.hazards.add(RAFT_AT + Vector3(cos(a) * 9.0, -0.5, sin(a) * 9.0), k[0], k[1], 1.6)
		await create_timer(1.0).timeout


func add_climbers() -> void:
	for i in 60:
		var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
		k.city = city
		city.add_child(k)
		k.global_position = RAFT_AT + Vector3(cos(TAU * i / 60.0) * 8.0, 1.0, sin(TAU * i / 60.0) * 8.0)
	await settle()
	print("60 climbers")


## The front alone: one view of the raft by day and in the storm.
func storm_cost() -> void:
	for on: bool in [false, true]:
		storm(on)
		await steady("storm %s" % ("on" if on else "off"), DECK_EYE, RAFT_AT)


## As many fragment bodies as the game allows, afloat in sight.
func bodies_cost() -> void:
	_zones = false
	storm(false)
	await loaded(DECK_EYE, RAFT_AT)
	for i in Bodies.MAX_BODIES * 2:
		if city.bodies.all().size() >= Bodies.MAX_BODIES:
			break
		city.bodies.spawn(RAFT_AT + Vector3(i % 8 * 2.0, 0.3, 8.0 + i / 8 * 2.0), 0.6, Mat.FOAM)
	print("%d fragment bodies" % city.bodies.all().size())
	await steady("%d bodies" % city.bodies.all().size(), DECK_EYE, RAFT_AT + Vector3(7, 0, 14))


## The worst bite to refuse: the stalk under a 6 m cube of concrete, all of it inside the loosening box, so the dry run
## follows the whole cube before it says no.
func chew_cost() -> void:
	var at := Vector3(-30, 0, -30)
	var bite := at + Vector3(0, 7, 0)
	await loaded(at + Vector3(14, 14, 14), bite)
	city.world.build_box(Transform3D(Basis(), at + Vector3(0, 4, 0)), Vector3(0.25, 4, 0.25), Mat.CONCRETE, true)
	city.world.build_box(Transform3D(Basis(), at + Vector3(0, 10.75, 0)), Vector3(3, 3, 3), Mat.CONCRETE, true)
	await settle()
	var ms := PackedFloat64Array()
	var refused := true
	for i in 11:
		var t := Time.get_ticks_usec()
		refused = city.world.would_loosen(bite, Climber.CHEW_RADIUS, Climber.CHEW_LOOSEN_MAX) and refused
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
	rows["chew dry run"] = {"refused": refused, "ms_p50": percentile(ms, 50), "ms_max": percentile(ms, 100)}
	print("chew dry run: refused %s, p50 %.2f ms, max %.2f ms" % [refused, percentile(ms, 50), percentile(ms, 100)])


## The player on a wall 200 m over the water and 40 climbers coming up it from the water, all but the last few
## more than 35 m off: each has its own collision round it (Mutant's anchor) and moves it as it climbs.
func perch_cost() -> void:
	var foot := Vector3(-60, 0, 60)
	var top := foot + Vector3(0, 200, 0)
	for y: float in [16.25, 68.75, 121.25, 173.75]: # a piece at a time, each with the ground round it loaded
		await loaded(foot + Vector3(14, y, 14), foot + Vector3(0, y, 0))
		city.world.build_box(Transform3D(Basis(), foot + Vector3(0, y, 0)), Vector3(12, 26.25, 2), Mat.CONCRETE, true)
	await loaded(top + Vector3(10, 2, 10), top)
	player.global_position = top + Vector3(0, 0.2, 0)
	player.active = false
	for i in 40:
		var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
		k.city = city
		city.add_child(k)
		k.global_position = foot + Vector3(-11.0 + i % 20 * 1.1, -0.5, 3.0 + i / 20 * 1.5)
	await create_timer(3.0).timeout
	player.camera.top_level = true # the eye apart, the player on the wall
	player.camera.global_position = top + Vector3(16, 6, 16)
	player.camera.look_at(foot + Vector3(0, 120, 0))
	await measure("perch climbers", -1, func(_s: float) -> void: pass, 30.0)
	var anchored := 0
	var highest := -INF
	for m: Mutant in get_nodes_in_group(&"mutant"):
		anchored += 1 if m._anchor.enabled else 0
		highest = maxf(highest, m.global_position.y)
	rows["perch climbers"]["anchored_at_end"] = anchored
	rows["perch climbers"]["highest_y"] = highest
	print("perch: %d anchored at the end, highest at %.0f m" % [anchored, highest])
	player.camera.top_level = false
	for m in get_nodes_in_group(&"mutant"):
		m.queue_free()
