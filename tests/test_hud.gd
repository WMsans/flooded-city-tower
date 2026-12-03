# tests/run.sh hud
# Nintendo-style reticle prompt pills and radial tear progress ring.
extends TestLib


func _run() -> void:
	var c := await city()
	var p := player(c, Vector3(0, 2.1, 3))
	await wait(0.5)

	var hud: CanvasLayer = load("res://game/ui/hud.tscn").instantiate()
	hud.player = p
	_root.add_child(hud)
	await step(2)

	print("hud structure")
	check(hud.get_node_or_null(^"Hint") == null, "old plain-text Hint label removed")
	var prompts := hud.get_node_or_null(^"ReticlePrompts") as ReticlePrompts
	var ring := hud.get_node_or_null(^"TearRing") as TearRing
	check(prompts != null, "ReticlePrompts node present")
	check(ring != null, "TearRing node present")
	if prompts == null or ring == null:
		return

	print("reticle prompts")
	prompts.set_prompts([], false)
	check(prompts.visible_pill_count() == 0, "empty prompts shows 0 pills")
	var base_children: int = prompts.get_child_count()
	check(base_children == 2, "2 pooled pill nodes pre-allocated (%d)" % base_children)

	prompts.set_prompts([{"key": "E", "label": "Open", "accent": &""}], false)
	check(prompts.visible_pill_count() == 1 and prompts.pill_labels() == ["Open"], "single prompt renders 1 pill")
	var p0: PanelContainer = prompts.get_child(0)
	check(p0.get_node(^"Row/Keycap").visible and not p0.get_node(^"Row/Mouse").visible, "key E shows keycap badge, not mouse icon")
	check((p0.get_node(^"Row/Keycap/Key") as Label).text == "E", "keycap text is E")

	prompts.set_prompts([
		{"key": "E", "label": "Glue", "accent": &"glue"},
		{"key": "F", "label": "Detach", "accent": &""},
		{"key": "R", "label": "Rotate", "accent": &""},
	], true)
	check(prompts.visible_pill_count() == 2 and prompts.pill_labels() == ["Glue", "Detach"], "strictly caps at 2 pills even if 3 passed")
	check(prompts.get_child_count() == base_children, "no per-update child allocation")
	var glue_box := p0.get_theme_stylebox(&"panel") as StyleBoxFlat
	var p1: PanelContainer = prompts.get_child(1)
	var def_box := p1.get_theme_stylebox(&"panel") as StyleBoxFlat
	check(glue_box != null and def_box != null and glue_box != def_box and glue_box.border_color.g > 0.8, "glue accent uses emerald highlight style")
	check(p1.modulate.a < 1.0, "second pill is subtly dimmed (%.2f)" % p1.modulate.a)

	prompts.set_prompts([{"key": "RMB", "label": "Splash", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "RMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"RMB", "RMB mouse icon highlights right button")
	prompts.set_prompts([{"key": "LMB", "label": "Grab", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "LMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"LMB", "LMB mouse icon highlights left button")

	print("tear ring")
	ring.set_progress(0.0)
	check(not ring.visible, "tear ring hidden at 0.0")
	ring.set_progress(0.5)
	check(ring.visible and is_equal_approx(ring.progress, 0.5), "tear ring visible at 0.5")
	ring.set_progress(0.0)
	check(not ring.visible, "tear ring hides again at 0.0")

	print("live hud binding")
	var crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	crate.freeze = true
	_root.add_child(crate)
	crate.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(crate.global_position)
	await step(3)
	await process_frame
	check(prompts.visible_pill_count() == 2 and prompts.pill_labels() == ["Open", "Grab"], "HUD _process reflects aimed crate prompts (%s)" % [prompts.pill_labels()])
	crate.queue_free()
	await step(3)
	await process_frame
	check(prompts.visible_pill_count() == 0, "HUD clears prompt when target gone")
