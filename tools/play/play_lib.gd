class_name PlayLib
extends SceneTree
## Base of every play script (tools/play/scripts/*.gd, run with tools/play/play.sh): the real game scene with its clock
## held, so the night never comes, and a non-local player that the script drives through the same calls the keyboard
## reaches. Subclasses override _play(). Everything a run does goes to <out>/report.md as it happens, so a run that
## dies still leaves its report.

const FPS := 60 ## play.sh runs with --fixed-fps 60: a second of play is 60 physics frames, however fast the machine is

var city: CityWorld
var player: Player
var hand: GameHand
var bonds: BondServer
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
var ground: Vector3 ## the centre of the foundation's top: a 16 x 16 m square of dry, anchored ground; water all round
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
	player.camera.current = true
	player._add_vignette()
	player.active = true
	var hud: Node = load("res://game/ui/hud.tscn").instantiate()
	hud.player = player
	main.add_child(hud)
	hand = player.hand
	bonds = city.bonds
	var f := city.foundation_aabb()
	ground = Vector3(f.get_center().x, f.end.y, f.get_center().z)
	# The Core starts mid-foundation, and the glue takes it over the part a play aims at: it waits in a corner.
	main.core.global_position = ground + Vector3(6.5, 0.6, 6.5)
	watchdog = preload("res://tools/play/watchdog.gd").new()
	watchdog.bonds = bonds
	watchdog.hand = hand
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


## Readable state of the builds near the player, the hand and the prompts on screen.
func state_text() -> String:
	var s := state()
	var out := "player: at %s, yaw %.0f, pitch %.0f, state %d\nhand: %s\nprompts: %s\n" % [_v(player.global_position),
		rad_to_deg(player.rotation.y), rad_to_deg(player.camera.rotation.x), player.state, JSON.stringify(s.hand), ", ".join(s.prompts)]
	for b: Dictionary in s.builds:
		out += "build %s at %s v=%s spin=%s%s%s\n" % [b.parts, b.at, b.v, b.spin, " ANCHORED" if b.anchored else "",
			(" devices=" + JSON.stringify(b.devices)) if not b.devices.is_empty() else ""]
	return out


## The builds within 30 m (nearest first, at most 12), the hand, and the prompts the HUD shows.
func state() -> Dictionary:
	var seen := {}
	var builds: Array[Dictionary] = []
	var near: Array = city.parts.get_children().filter(func(n: Node) -> bool:
		return n is RigidBody3D and is_instance_valid(n) and n.global_position.distance_to(player.global_position) < 30.0)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	for p: RigidBody3D in near:
		if seen.has(p) or builds.size() >= 12:
			continue
		var ps: Array = bonds.get_parts(p)
		if ps.is_empty():
			ps = [p]
		var devices := []
		for q: RigidBody3D in ps:
			seen[q] = true
			var d := DeviceTable.device(q)
			if d:
				devices.append({part = String(q.name), on = d.active, wear = "%.1f/%.0f" % [d.wear, d.durability]})
		var body: RigidBody3D = bonds.body_of(p) if bonds.body_of(p) else p
		builds.append({parts = ps.map(func(q: Node) -> String: return String(q.name)), at = _v(body.global_position),
			v = _v(body.linear_velocity), spin = _v(body.angular_velocity), anchored = bonds.is_anchored(p), devices = devices})
	var h := {holding = hand.is_holding(), last_why = String(hand.last_why)}
	if hand.is_holding() and is_instance_valid(hand.part):
		h.part = String(hand.part.name)
		h.immovable = hand.immovable
		var cand := hand.get_bond_candidate()
		if not cand.is_empty():
			h.preview = {other = String(cand.other.name) if cand.other else "", anchor = cand.get("anchor", false)}
	var prompts: Array = player.interaction.prompts().map(func(p: Dictionary) -> String: return "%s %s" % [p.key, p.label])
	return {builds = builds, hand = h, prompts = prompts}


# --- verbs: every one logs a line; setup (spawn) is the only one that is not something a player does -----------------

const BUCKET := "res://game/items/bucket.tscn"
const PIECES := {&"slab": Vector3(1.0, 0.25, 1.0), &"plank": Vector3(1.5, 0.25, 0.25), &"block": Vector3(0.5, 0.5, 0.5)} ## half sizes, timber

## Setup only: a device of the DeviceTable, a bucket, or a timber slab / plank / block torn from voxels built at `at`.
func spawn(what: StringName, at: Vector3, yaw_deg := 0.0) -> RigidBody3D:
	var p: RigidBody3D
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at)
	if PIECES.has(what):
		city.world.build_box(xf, PIECES[what], Mat.TIMBER, true)
		await until(5.0, func() -> bool: return city.world.get_pending_count() == 0)
		await step(5)
		p = city.bridge.tear_box(xf, PIECES[what] + Vector3(0.1, 0.1, 0.1), 250)
	elif what == &"bucket" or DeviceTable.NAMES.has(what):
		p = (load(BUCKET) if what == &"bucket" else DeviceTable.scene(what)).instantiate()
		city.parts.add_child(p)
		p.global_transform = xf
	if p == null:
		log_line("spawn", "FAILED %s at %s" % [what, _v(at)])
		return null
	p.add_to_group(&"kept")
	p.name = "%s%d" % [String(what).to_pascal_case(), p.get_instance_id() % 1000]
	log_line("spawn", "%s at %s" % [p.name, _v(at)])
	return p


const TURN_RATE := 6.0 ## rad/s the harness turns the head at: a brisk mouse, not a teleport (a held build swings with it)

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
	await _turn_to(func() -> Vector3: return bonds.get_part_transform(part).origin if _alive(part) else player.camera.global_position - player.camera.global_basis.z)
	if not _alive(part):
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


## One key press and release, through Interaction.handle_action (what the keyboard reaches). Returns what pressing did.
func press(action: StringName) -> bool:
	var did := player.interaction.handle_action(action, true)
	await step(1)
	player.interaction.handle_action(action, false)
	await step(1)
	log_line("press", "%s -> %s" % [action, did])
	return did


func down(action: StringName) -> bool:
	var did := player.interaction.handle_action(action, true)
	await step(1)
	log_line("down", "%s -> %s" % [action, did])
	return did


func up(action: StringName) -> void:
	player.interaction.handle_action(action, false)
	await step(1)
	log_line("up", String(action))


func hold(action: StringName, s: float) -> bool:
	var did := await down(action)
	await wait(s)
	await up(action)
	return did


## Aim at `part` and click. True when the hand then holds it.
func grab(part) -> bool:
	if not _alive(part):
		log_line("grab", "refused: the part is gone")
		return false
	var what := String(part.name)
	if not await look_at_part(part):
		log_line("grab", "refused: %s went before the click" % what)
		return false
	await step(2) # the crosshair's aim is refreshed on the physics frame
	await press(&"primary")
	var ok: bool = _alive(part) and hand.is_holding() and hand.part == part
	log_line("grab", "%s: %s%s" % [what, "holding" if ok else "NOT holding",
		"" if ok or hand.last_why == &"" else " (last_why %s)" % hand.last_why])
	return ok


## R held and a move key per step: left/right turn about world up, forward/back about the camera's right (45 each).
func rotate(dir: StringName, steps := 1) -> void:
	var key: StringName = {&"left": &"move_left", &"right": &"move_right", &"forward": &"move_forward", &"back": &"move_back"}[dir]
	await down(&"rotate_hold")
	for i in steps:
		await press(key)
	await up(&"rotate_hold")


## The wheel: positive pushes the held build away, negative pulls it in (0.5 m a notch).
func pull(notches: int) -> void:
	for i in absi(notches):
		await press(&"scroll_up" if notches > 0 else &"scroll_down")


## Aim at `p` and scroll until the hold point is there: how a player brings the held build to a spot. Waits for it to
## arrive and settle (at most 3 s). True when the held part ended within 0.75 m of `p`.
func carry_to(p: Vector3) -> bool:
	if not hand.is_holding():
		log_line("carry", "not holding anything")
		return false
	await _turn_to(func() -> Vector3: return p)
	var notches := roundi((player.camera.global_position.distance_to(p) - hand.hold_distance) / Interaction.PUSH_PULL_STEP)
	for i in absi(notches):
		player.interaction.handle_action(&"scroll_up" if notches > 0 else &"scroll_down", true)
	# Arrived and settled, as a player would wait to see it: the hand drives the build at offset/dt, so a build let go
	# while still closing in keeps that speed.
	await until(3.0, func() -> bool: return _held_at().distance_to(p) < 0.3 and hand.is_holding() \
		and is_instance_valid(hand.body) and hand.body.linear_velocity.length() < 0.5)
	var gap := _held_at().distance_to(p) if hand.is_holding() else INF
	log_line("carry", "%s to %s: %s" % [hand.part.name if hand.is_holding() else "?", _v(p),
		"%.2f m off" % gap if gap < INF else "DROPPED on the way"])
	return gap < 0.75


func _held_at() -> Vector3:
	return bonds.get_part_transform(hand.part).origin if hand.is_holding() and is_instance_valid(hand.part) else Vector3.INF


## Hold an input action for `s` seconds through the Input singleton, for what reads it there (a ridden steering stick,
## the stick's primary pulse). Injected into this game only; the real keyboard is never read.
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


## While holding `part`, turns it (45 degrees a step, as the player does at the spot it will be glued, since a held build
## follows the camera's yaw) until its local `axis` points along world `dir` (`both`: or the opposite way too).
func face(part: RigidBody3D, axis: Vector3, dir: Vector3, both := false, max_steps := 8, within := 0.92) -> bool:
	for i in max_steps:
		var d := (bonds.get_part_transform(part).basis * axis).normalized().dot(dir.normalized())
		if (absf(d) if both else d) > within:
			return true
		await rotate(&"left")
		await wait(0.15)
	return false


## The usual building move: grab `part`, turn it (`turns` of rotate's dirs, e.g. [&"left", &"left"]), carry it to `at`,
## glue it there and let go. Takes a shot just before the glue. True when it glued.
func attach(part, at: Vector3, turns: Array = [], label := "") -> bool:
	if not await grab(part):
		return false
	for t: StringName in turns:
		await rotate(t)
	await carry_to(at)
	await wait(0.3)
	await shot("preview-" + (label if label else String(part.name)))
	var ok := await glue()
	await drop()
	return ok


## E while holding: glue to what the preview shows.
func glue() -> bool:
	if not hand.is_holding():
		log_line("glue", "not holding anything")
		return false
	var cand := hand.get_bond_candidate()
	watchdog.expect_release = cand.get("anchor", false) # anchoring lets go by design
	var ok := await press(&"interact")
	await step(1)
	watchdog.expect_release = false
	log_line("glue", "%s (preview was %s)" % ["glued" if ok else "REFUSED",
		"none" if cand.is_empty() else "%s -> %s" % [cand.part.name, cand.other.name if cand.other else "?"]])
	return ok


## F while holding: shake the held part off everything it is glued to.
func unglue() -> bool:
	return await press(&"detach")


func drop() -> bool:
	return await _released(&"primary")


func throw() -> bool:
	return await _released(&"secondary")


## A press that is meant to end the hold: the watchdog must not call it a drop. Nothing held, nothing pressed: LMB with
## empty hands would grab whatever is aimed at.
func _released(action: StringName) -> bool:
	if not hand.is_holding():
		log_line("release", "%s: nothing held" % action)
		return false
	watchdog.expect_release = true
	var did := await press(action)
	await step(1)
	watchdog.expect_release = false
	return did


## Switch `part`'s device on, if it is off (it may already be on: see the findings).
func turn_on(part) -> bool:
	if _alive(part) and DeviceTable.device(part) and DeviceTable.device(part).active:
		log_line("switch", "%s is already on" % part.name)
		return true
	return await switch(part)


## E with empty hands, aimed at a device: walks within reach first. True when its devices changed state.
func switch(part) -> bool:
	if not _alive(part) or DeviceTable.device(part) == null:
		log_line("switch", "no device there")
		return false
	if hand.is_holding():
		log_line("switch", "hands are full")
		return false
	var what := String(part.name)
	var at: Vector3 = bonds.get_part_transform(part).origin
	if player.camera.global_position.distance_to(at) > Inventory.REACH - 0.5:
		await walk_to(at, 2.0, 4.0)
	if player.camera.global_position.distance_to(at) > Inventory.REACH:
		log_line("switch", "%s is out of reach (%.1f m)" % [what, player.camera.global_position.distance_to(at)])
	if not await look_at_part(part):
		log_line("switch", "refused: %s went before the press" % what)
		return false
	await step(2)
	if not _alive(part):
		log_line("switch", "refused: %s went before the press" % what)
		return false
	var was: bool = DeviceTable.device(part).active
	await press(&"interact")
	var ok: bool = _alive(part) and DeviceTable.device(part).active != was
	log_line("switch", "%s: %s" % [what, ("on" if not was else "off") if ok else "NOTHING CHANGED"])
	return ok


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
