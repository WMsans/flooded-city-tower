extends SceneTree
## Flight benchmark (tools/perf/fly.sh): the real game, creative-style flight on a fixed route, one CSV row a frame.
## DynamicResolution is removed unless --drs, so the numbers are the native-resolution cost.

const LEGS := [[40.0, 0.0, 12.0], [40.0, 90.0, 12.0], [40.0, 180.0, 12.0], [40.0, 270.0, 12.0], [12.0, 45.0, 12.0]] # m/s, heading deg, s
const ALTITUDE := 30.0 # m above the start

var out := ""
var flags := {}
var main: Node
var city: CityWorld
var player: Player
var rows: PackedStringArray = []
var t := -1.0 # seconds into the route, < 0 before it
var _frame_at := 0
var _pre_at := 0
var _post_at := 0
var _phys_at := 0
var _phys_usec := 0
var _ticks := 0
var _script_ms := 0.0
var _draw_ms := 0.0
var _pipes := 0
var _eye := Vector3.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		else:
			flags[a.trim_prefix("--")] = true
	seed(1)
	main = load("res://game/main.tscn").instantiate()
	city = main.get_node(^"City")
	city.run_seed = 7
	player = main.get_node(^"Player")
	player.is_local = false
	if not flags.has("drs"):
		var drs := city.get_node_or_null(^"DynamicResolution")
		if drs:
			drs.free()
	for f: String in flags:
		if f.begins_with("threads="):
			city.get_node(^"World").threads = int(f.get_slice("=", 1))
	root.add_child(main)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await city.ready_to_play
	var warm := 0
	while warm < 300 or (city.world.get_pending_count() > 0 and warm < 3000):
		await process_frame
		warm += 1
	_apply_flags()
	print("FLY start, warm frames %d, size %s, scale %.2f, stats %s" % [warm, root.size, root.scaling_3d_scale, city.world.get_stats()])
	var origin := player.global_position + Vector3.UP * ALTITUDE
	player.global_position = origin
	physics_frame.connect(_physics)
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_pre_at = Time.get_ticks_usec()
		_script_ms = (_pre_at - _frame_at) / 1000.0)
	RenderingServer.frame_post_draw.connect(func() -> void:
		_post_at = Time.get_ticks_usec()
		_draw_ms = (_post_at - _pre_at) / 1000.0)
	process_frame.connect(_frame)
	t = 0.0


func _physics() -> void:
	_ticks += 1
	_phys_at = Time.get_ticks_usec()
	var at := t
	for leg: Array in LEGS:
		if at < leg[2]:
			var yaw := deg_to_rad(leg[1])
			player.active = false
			player.velocity = Vector3.ZERO
			player.global_position += Vector3(-sin(yaw), 0, -cos(yaw)) * float(leg[0]) / 60.0
			player.rotation.y = rotate_toward(player.rotation.y, yaw, 2.0 / 60.0)
			player._look_pitch = -0.25
			t += 1.0 / 60.0
			return
		at -= leg[2]
	_finish()


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if _frame_at != 0 and t > 0.0:
		var vp := root.get_viewport_rid()
		var pipes := 0
		for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
				Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
			pipes += int(Performance.get_monitor(m))
		var st := city.world.get_stats()
		rows.append("%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%d,%d,%d,%d,%d,%d,%.4f" % [t, (now - _frame_at) / 1000.0, _script_ms, _draw_ms,
			RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_gpu(vp), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _ticks,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			st.pending, st.meshes, pipes - _pipes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), (player.camera.global_position - _eye).length()])
		_eye = player.camera.global_position
		_pipes = pipes
	_ticks = 0
	_frame_at = now


## --no_<thing> switches one cost off, to attribute it.
func _apply_flags() -> void:
	var env := city.environment
	if flags.has("no_ssao"): env.ssao_enabled = false
	if flags.has("no_glow"): env.glow_enabled = false
	if flags.has("no_shadows"):
		city.sun.shadow_enabled = false
		city.moon.shadow_enabled = false
	for e in city.world_environment.compositor.compositor_effects:
		if flags.has("no_cel") and e is CelEffect: e.enabled = false
		if flags.has("no_atmo") and e is AtmosphereEffect: e.enabled = false
	if flags.has("no_water"): city.flood.visible = false
	if flags.has("no_chem"): city.world.chemistry_enabled = false
	for f: String in flags:
		if f.begins_with("off="): # City/<node>: stop its processing
			for n in f.get_slice("=", 1).split(","):
				city.get_node(n).process_mode = Node.PROCESS_MODE_DISABLED
	for n: String in ["Atmosphere", "Weather", "Flames", "HUD"]:
		if flags.has("no_" + n.to_lower()):
			main.get_node(n).process_mode = Node.PROCESS_MODE_DISABLED
			main.get_node(n).set(&"visible", false)


func _finish() -> void:
	t = -1.0
	physics_frame.disconnect(_physics)
	process_frame.disconnect(_frame)
	var f := FileAccess.open(out.path_join("frames.csv"), FileAccess.WRITE)
	f.store_line("t,wall,script,draw,rcpu,rgpu,phys,ticks,draws,prims,pending,meshes,pipelines,nodes,moved")
	for r in rows:
		f.store_line(r)
	f.close()
	print("FLY done %d frames, stats %s" % [rows.size(), city.world.get_stats()])
	quit()
