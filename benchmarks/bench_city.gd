extends SceneTree
## The performance gate: the city at 1080p, bare and under a siege's load, in a real window.
##   godot --path . --script benchmarks/bench_city.gd [-- --seed=7 --frames=240 --load-only --only=flight --shadow=160 --far=2 --view=128]
## The load is a 300-part timber and steel tower on the foundation with about 30 parts burning, and 60 stand-in
## crawlers (rigid capsules feeling with 6 rays a tick). Then the elements: the crawlers give way to 60 real climbers
## (states on their bodies), and the tower's parts are kept 100 burning, 100 frozen and 100 charged. VSync off,
## dynamic resolution on.
## Writes benchmarks/results/city_<time>.json and prints one line a row.

const TARGET := 16.7
const PART := Vector3(2, 1, 2)

var city: CityWorld
var player: Player
var rows := {}
var frames := 240
var only := ""
var crawlers: Array[RigidBody3D] = []
var tower: Array[RigidBody3D] = []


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
	var main: Node = load("res://game/main.tscn").instantiate()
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
	print("load %d ms to playable, %d ms to quiet, window %s" % [load_ms, Time.get_ticks_msec() - t0, DisplayServer.window_get_size()])
	rows["load"] = {"playable_ms": load_ms, "quiet_ms": Time.get_ticks_msec() - t0, "window": str(DisplayServer.window_get_size())}
	if not "--load-only" in OS.get_cmdline_user_args():
		await all_views("bare")
	await add_load()
	await all_views("load")
	if not "--no-elements" in OS.get_cmdline_user_args():
		await add_elements()
		await all_views("elements")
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
	var eye := Vector3(0, 4.0, 12.0) if tag == "load" else Vector3(0, 4.0, 0)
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
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		scale = minf(scale, root.get_viewport().scaling_3d_scale)
		scales.append(root.get_viewport().scaling_3d_scale)
		ticks.append(city.world.get_stats().get("chem_tick_ms", 0.0))
	var row := {"p50": percentile(times, 50), "p99": percentile(times, 99), "max": percentile(times, 100), "scale": scale, "scale_p50": percentile(scales, 50),
		"tick_p95": percentile(ticks, 95), "gpu_p50": percentile(gpu, 50), "gpu_p99": percentile(gpu, 99),
		"cpu_p50": percentile(cpu, 50), "cpu_p99": percentile(cpu, 99), "process_p99": percentile(process, 99), "physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0}
	rows[tag] = row
	if tag.begins_with("load") or tag.begins_with("elements"):
		row["parts"] = tower.filter(func(p: Variant) -> bool: return is_instance_valid(p)).size()
		row["burning"] = rows.get("burning", {}).get("parts", 0)
		print("    parts %d, burning %d" % [row.parts, row.burning])
	print("%-24s p50 %5.1f  p99 %5.1f  max %5.1f  scale %.2f (p50 %.2f)  tick p95 %4.1f  physics %.1f  gpu %.1f/%.1f  cpu %.1f/%.1f" %
		[tag, row.p50, row.p99, row.max, row.scale, row.scale_p50, row.tick_p95, row.physics_ms, row.gpu_p50, row.gpu_p99, row.cpu_p50, row.cpu_p99])


func percentile(samples: PackedFloat64Array, p: float) -> float:
	var s := samples.duplicate()
	s.sort()
	return s[clampi(int(round(p / 100.0 * (s.size() - 1))), 0, s.size() - 1)]


## The siege: the tower in one block of the foundation, its foot anchored, timber of it on fire, and the crawlers.
func add_load() -> void:
	player.global_position = Vector3(0, 2, 12)
	await settle()
	var w := city.world
	var base := Vector3(-5, 2, -5)
	for i in 300:
		var at := base + Vector3(i % 5, floorf(i / 25.0), (i / 5) % 5) * PART + PART * 0.5
		w.build_box(Transform3D(Basis(), at), PART * 0.5, Mat.STEEL if i % 3 == 0 else Mat.TIMBER, true)
	await settle()
	for i in 300:
		var at := base + Vector3(i % 5, floorf(i / 25.0), (i / 5) % 5) * PART + PART * 0.5
		var p: RigidBody3D = city.bridge.tear_box(Transform3D(Basis(), at), PART * 0.5, 250)
		if p == null:
			continue
		p.freeze = true
		tower.append(p)
	w.dig_box(Transform3D(Basis(), base + Vector3(5, 6.5, 5)), Vector3(6, 6.4, 6), 250, true) # the tear's leavings
	await settle()
	var pairs := []
	for a in tower:
		for b in tower:
			if a.get_instance_id() < b.get_instance_id() and a.global_position.distance_to(b.global_position) < 2.3:
				pairs.append([a, b])
	city.bonds.bond_all(pairs)
	for p in tower:
		if p.global_position.y > 3.2:
			city.bonds.set_anchored(p, false)
	for i in 60:
		var c := RigidBody3D.new()
		c.set_script(load("res://benchmarks/crawler.gd"))
		c.set(&"turn", TAU * i / 60.0)
		city.add_child(c)
		crawlers.append(c)
	player.global_position = Vector3(0, 2, 12)
	_keep_burning()
	print("%d parts, %d bonds, %d crawlers" % [tower.size(), city.bonds.get_bond_count(), crawlers.size()])


## The elements: real climbers for the crawlers, and a third of the tower each burning, frozen and charged.
func add_elements() -> void:
	_states = true
	for c in crawlers:
		c.queue_free()
	crawlers.clear()
	for i in 60:
		var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
		k.city = city
		city.add_child(k)
		k.global_position = Vector3(cos(TAU * i / 60.0) * 9.0, 2.6, sin(TAU * i / 60.0) * 9.0)
	_keep_states()
	await settle()
	print("elements: 60 climbers; parts kept 100 burning, 100 frozen, 100 charged")


var _states := false


func _keep_states() -> void:
	while true:
		var live: Array = tower.filter(func(p: Variant) -> bool: return is_instance_valid(p))
		var burning := 0
		for i in live.size():
			var p: RigidBody3D = live[i]
			var f: VoxelFragment = city.bridge.fragment_of(p)
			if f == null:
				continue
			match i % 3:
				0:
					if f.is_burning():
						burning += 1
					elif f.get_materials().has(Mat.TIMBER):
						city.world.add_element_sphere(p.global_position, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 0.5)
				1:
					city.world.add_element_sphere(p.global_position, 0.9, {"temperature": -60.0}, 1.2, 4.0)
				2:
					city.world.add_element_sphere(p.global_position, 0.9, {"charge": 1.0}, 1.2, 8.0)
		rows["burning"] = {"parts": burning}
		await create_timer(1.0).timeout


## About 30 timber parts alight for as long as the rows take: relit, as they burn away in seconds.
func _keep_burning() -> void:
	while not _states:
		var burning := 0
		var cold: Array[RigidBody3D] = []
		for p: Variant in tower:
			if not is_instance_valid(p):
				continue
			var f: VoxelFragment = city.bridge.fragment_of(p)
			if f and f.is_burning():
				burning += 1
			elif f and f.get_materials().has(Mat.TIMBER):
				cold.append(p)
		for i in mini(30 - burning, mini(cold.size(), 3)):
			city.world.add_element_sphere(cold[i].global_position, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 0.5)
		rows["burning"] = {"parts": burning}
		await create_timer(1.0).timeout
