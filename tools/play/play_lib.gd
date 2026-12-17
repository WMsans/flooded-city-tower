class_name PlayLib
extends SceneTree
## Base of every play script (tools/play/scripts/*.gd, run with tools/play/play.sh): the real game scene with its clock
## held, so the night never comes, and a non-local player that the script drives by intent. Subclasses override _play().
## Everything a run does goes to <out>/report.md as it happens, so a run that dies still leaves its report.

const FPS := 60 ## play.sh runs with --fixed-fps 60: a second of play is 60 physics frames, however fast the machine is

var city: CityWorld
var player: Player
var bodies: Bodies
var main: Node
var out_dir := ""
var seed_used := 7
var _shots := 0
var _ok := 0
var _bad := 0
var _t0 := 0 ## physics frame the play began on
var _frames := 0
var _report: FileAccess
var _ended := false
var _aborted := "" ## the script error that killed the play, if one did
var watchdog: Node
var ground: Vector3 ## the centre of the foundation's top: a 16 x 16 m square of dry ground; water all round
var _anomaly_shot := {} ## kind -> frame of its last shot


## Override: the play. May await.
func _play() -> void:
	pass


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--seed="):
			seed_used = int(a.trim_prefix("--seed="))
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("play")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_report = FileAccess.open(out_dir.path_join("report.md"), FileAccess.WRITE)
	_report.store_line("# %s (seed %d)\n" % [(get_script() as Script).resource_path.get_file().get_basename(), seed_used])
	_report.store_line("## Timeline\n")
	OS.add_logger(_ErrorCatcher.new(self))
	physics_frame.connect(func() -> void: _frames += 1)
	await _boot()
	_t0 = _frames
	await _play()
	finish()


func _boot() -> void:
	main = load("res://game/main.tscn").instantiate()
	city = main.get_node(^"City")
	city.run_seed = seed_used
	player = main.get_node(^"Player")
	player.is_local = false # driven by intent; never reads or captures the real mouse and keyboard
	root.add_child(main)
	if not main.is_node_ready():
		await main.ready
	city.ready_to_play.disconnect(main._start) # the clock stays held: no night, no swarm, no loot
	await city.ready_to_play
	main.wreck = Start.wreck(city, main._start_at)
	player.camera.current = true
	player._add_vignette()
	player.active = true
	var hud: Node = load("res://game/ui/hud.tscn").instantiate()
	hud.player = player
	main.add_child(hud)
	bodies = city.bodies
	var f := city.foundation_aabb()
	ground = Vector3(f.get_center().x, f.end.y, f.get_center().z)
	watchdog = preload("res://tools/play/watchdog.gd").new()
	main.add_child(watchdog)
	watchdog.flagged.connect(_on_flagged)
	await step(30)
	log_line("boot", "city seed %d ready; player at %s" % [seed_used, _v(player.global_position)])


# --- record ---------------------------------------------------------------------------------------------------------

## One timeline line: time since the play began, a kind, the text.
func log_line(kind: String, text: String) -> void:
	var line := "- `%6.2fs` **%s** %s" % [float(_frames - _t0) / FPS, kind, text]
	print(line)
	if _report:
		_report.store_line(line)
		_report.flush()


## What the script expected at this point, in words.
func note(text: String) -> void:
	log_line("note", text)


## A check the script makes. Logged ok or FAIL; never stops the play.
func expect(ok: bool, what: String) -> bool:
	if ok:
		_ok += 1
	else:
		_bad += 1
	log_line("ok" if ok else "FAIL", what)
	return ok


## A PNG of what the player sees, with the state at that moment. Returns its path.
func shot(label: String) -> String:
	await RenderingServer.frame_post_draw
	_shots += 1
	var file := "%03d-%s.png" % [_shots, label.validate_filename()]
	var path := out_dir.path_join(file)
	root.get_texture().get_image().save_png(path)
	log_line("shot", "%s\n\n  ![%s](%s)\n" % [label, label, file])
	var s := state_text()
	if s != "":
		log_line("state", "\n```\n%s```" % s)
	return path


## Readable state of the bodies near the player.
func state_text() -> String:
	var s := state()
	var out := "player: at %s, yaw %.0f, pitch %.0f, state %d\n" % [_v(player.global_position),
		rad_to_deg(player.rotation.y), rad_to_deg(player.camera.rotation.x), player.state]
	for b: Dictionary in s.bodies:
		out += "body %s at %s v=%s spin=%s%s\n" % [b.name, b.at, b.v, b.spin, " FROZEN" if b.frozen else ""]
	return out


## The bodies within 30 m (nearest first, at most 12).
func state() -> Dictionary:
	var list: Array[Dictionary] = []
	var near: Array = city.parts.get_children().filter(func(n: Node) -> bool:
		return n is RigidBody3D and is_instance_valid(n) and n.global_position.distance_to(player.global_position) < 30.0)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	for p: RigidBody3D in near:
		if list.size() >= 12:
			break
		list.append({name = String(p.name), at = _v(p.global_position),
			v = _v(p.linear_velocity), spin = _v(p.angular_velocity), frozen = p.freeze})
	return {bodies = list}


# --- verbs: every one logs a line; setup (spawn) is the only one that is not something a player does -----------------

const PIECES := {&"slab": Vector3(1.0, 0.25, 1.0), &"plank": Vector3(1.5, 0.25, 0.25), &"block": Vector3(0.5, 0.5, 0.5)} ## half sizes, timber

## Setup only: a timber slab / plank / block torn from voxels built at `at`.
func spawn(what: StringName, at: Vector3, yaw_deg := 0.0) -> RigidBody3D:
	var p: RigidBody3D
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at)
	if PIECES.has(what):
		city.world.build_box(xf, PIECES[what], Mat.TIMBER, true)
		await until(5.0, func() -> bool: return city.world.get_pending_count() == 0)
		await step(5)
		p = city.bodies.tear_box(xf, PIECES[what] + Vector3(0.1, 0.1, 0.1), 250)
	if p == null:
		log_line("spawn", "FAILED %s at %s" % [what, _v(at)])
		return null
	p.name = "%s%d" % [String(what).to_pascal_case(), p.get_instance_id() % 1000]
	log_line("spawn", "%s at %s" % [p.name, _v(at)])
	return p


const TURN_RATE := 6.0 ## rad/s the harness turns the head at: a brisk mouse, not a teleport

## Turn body and head to look at `p` at TURN_RATE, as the mouse would.
func look_at(p: Vector3) -> void:
	await _turn_to(func() -> Vector3: return p)
	log_line("look", _v(p))


## Turn to a heading: yaw in degrees (0 looks along -Z, 90 along -X), pitch in degrees (+ up).
func look(yaw_deg: float, pitch_deg: float) -> void:
	var y := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	var dir := Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))
	await _turn_to(func() -> Vector3: return player.camera.global_position + dir * 10.0)
	log_line("look", "yaw %.0f pitch %.0f" % [yaw_deg, pitch_deg])


func look_at_part(part) -> bool: ## untyped: a freed part must reach the check, not fail the call
	if not _alive(part):
		log_line("look", "at a part that is gone")
		return false
	var what := String(part.name)
	var ref: WeakRef = weakref(part)
	await _turn_to(func() -> Vector3:
		var p: Variant = ref.get_ref()
		return (p as Node3D).global_position if _alive(p) else player.camera.global_position - player.camera.global_basis.z)
	if not _alive(ref.get_ref()):
		log_line("look", "at %s: it went while turning" % what)
		return false
	log_line("look", "at %s" % what)
	return true


func _turn_to(target: Callable) -> void:
	var step_max := TURN_RATE / FPS
	for i in 4 * FPS:
		var d: Vector3 = target.call() - player.camera.global_position
		var yaw := atan2(-d.x, -d.z)
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		var dy := wrapf(yaw - player.rotation.y, -PI, PI)
		var dp := pitch - player.camera.rotation.x
		if absf(dy) < 0.002 and absf(dp) < 0.002:
			break
		player.rotation.y += clampf(dy, -step_max, step_max)
		player.camera.rotation.x += clampf(dp, -step_max, step_max)
		await physics_frame


## Walk (by intent, as the keys would) until within `near` m of `p` on the ground plane. Keeps the head's pitch.
func walk_to(p: Vector3, near := 1.2, timeout := 8.0) -> bool:
	var ok := await until(timeout, func() -> bool:
		var d := p - player.global_position
		d.y = 0.0
		if d.length() < near:
			return true
		if player.state == Player.SWIM: # walked off the edge: a player would stop at the water
			return true
		player.rotation.y = atan2(-d.x, -d.z)
		player.intent.move = Vector2(0, -1)
		return false)
	player.intent.move = Vector2.ZERO
	log_line("walk", "to %s: %s (at %s)" % [_v(p), "arrived" if ok else "TIMED OUT", _v(player.global_position)])
	return ok


## Hold an input action for `s` seconds through the Input singleton. Injected into this game only; the real keyboard is never read.
func key(action: StringName, s: float) -> void:
	Input.action_press(action)
	log_line("key", "%s held %.1f s" % [action, s])
	await wait(s)
	Input.action_release(action)


func jump() -> void:
	player.intent.jump = true
	await step(2)
	player.intent.jump = false
	log_line("jump", "")


func _alive(p) -> bool:
	return is_instance_valid(p) and p is Node and not p.is_queued_for_deletion() and p.is_inside_tree()


func _on_flagged(kind: StringName, part: Node, detail: String) -> void:
	watchdog.flags[-1].t = float(_frames - _t0) / FPS # the timeline's clock, not the watchdog's
	log_line("ANOMALY", "%s %s: %s" % [kind, part.name if is_instance_valid(part) else "?", detail])
	if _frames - int(_anomaly_shot.get(kind, -FPS)) >= FPS: # one shot a kind a second
		_anomaly_shot[kind] = _frames
		shot("anomaly-" + kind)


func finish() -> void:
	if _ended:
		return
	_ended = true
	if _report and watchdog:
		_report.store_line("\n## Anomalies (%d)\n" % watchdog.flags.size())
		for f: Dictionary in watchdog.flags:
			_report.store_line("- `%6.2fs` %s %s: %s" % [f.get("t", 0.0), f.kind, f.part.name if is_instance_valid(f.part) else "?", f.detail])
	if _report and _aborted != "":
		_report.store_line("\n## Aborted by a script error\n\n`%s`\n\nThe play stopped there; what follows counts only what ran." % _aborted)
	if _report:
		_report.store_line("\n## Expectations\n\n%d ok, %d failed\n" % [_ok, _bad])
		_report.close()
		_report = null
	print("PLAY %s %d ok %d failed" % ["ABORTED" if _aborted != "" else "DONE", _ok, _bad])
	quit()


# --- time -----------------------------------------------------------------------------------------------------------

## n physics frames.
func step(n: int) -> void:
	for i in n:
		await physics_frame


## `s` seconds of game time (physics frames, not the wall clock).
func wait(s: float) -> void:
	await step(int(s * FPS))


## Waits until c() is true, at most `s` seconds of game time. Returns whether it became true.
func until(s: float, c: Callable) -> bool:
	for i in int(s * FPS):
		if c.call():
			return true
		await physics_frame
	return c.call()


static func _v(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


## Engine errors into the timeline. A script error in the play or the harness aborts the play's coroutine: Godot then
## resumes _initialize, which finishes the run; this marks it aborted first, so the run is not reported as a pass.
class _ErrorCatcher extends Logger:
	var lib: PlayLib

	var seen := {} ## a message is logged once: a NaN body can repeat one a thousand times a second (play.sh counts them)

	func _init(l: PlayLib) -> void:
		lib = l

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var what := "%s:%d %s %s" % [file.get_file(), line, code, rationale]
		if seen.has(what):
			return
		seen[what] = true
		var kind := "ENGINE " + ("SCRIPT ERROR" if error_type == ERROR_TYPE_SCRIPT else "ERROR")
		var main_thread := OS.get_thread_caller_id() == OS.get_main_thread_id()
		if main_thread: # in order, before the play's coroutine dies and the report closes
			lib.log_line(kind, "`%s` (%s)" % [what, function])
		else:
			lib.log_line.call_deferred(kind, "`%s` (%s)" % [what, function])
		var play_file := (lib.get_script() as Script).resource_path
		if error_type == ERROR_TYPE_SCRIPT and main_thread and (file.contains("tools/play/") or file == play_file):
			lib._aborted = what
