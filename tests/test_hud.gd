# tests/run.sh hud
# HUD structure, the sprayer readout and Nintendo-style reticle prompt pills.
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
	check(hud.get_node_or_null(^"Crosshair") != null, "Crosshair node present")
	var prompts := hud.get_node_or_null(^"ReticlePrompts") as ReticlePrompts
	check(prompts != null, "ReticlePrompts node present")
	check(hud.get_child_count() == 3, "HUD holds only Crosshair, ReticlePrompts and Readout (%d)" % hud.get_child_count())
	if prompts == null:
		return

	print("readout")
	var readout := hud.get_node(^"Readout") as RichTextLabel
	var shown := func() -> PackedStringArray: return readout.get_parsed_text().split("\n")
	check(shown.call() == PackedStringArray(["> -", "Stream", "P1"]), "empty tank, nozzle, pressure (%s)" % [shown.call()])
	c.world.build_box(Transform3D(Basis(), Vector3(0, 3.5, 0)), Vector3(1, 1.5, 0.5), Mat.FOAM, true)
	await settle(c.world)
	p.look_at_point(Vector3(0, 3.6, 0.5))
	check(p.sprayer.siphon_once() + p.sprayer.siphon_once() > 0, "a siphon draws")
	await step(2)
	var full := p.sprayer.chambers[0]
	check(shown.call()[0] == "> Foam %d" % full.amount, "shows the material and amount (%s)" % [shown.call()])
	full.state[&"wetness"] = 0.8
	full.state[&"temperature"] = 900.0
	full.state[&"oil"] = 0.2
	await step(2)
	check(shown.call()[0] == "> Foam %d \u2022 \u2022" % full.amount and readout.text.count("[color=") == 2,
		"a coloured dot for heat and for wet, none for a trace of oil (%s)" % readout.text)
	check(ThemeDB.fallback_font.has_char(0x2022), "and the font has the dot")
	p.sprayer.add_chamber()
	p.sprayer.select(1)
	p.sprayer.add_nozzle(&"wide_coat")
	p.sprayer.cycle_nozzle()
	p.sprayer.raise_pressure(5)
	await step(2)
	check(shown.call().size() == 4 and shown.call()[0].begins_with("  Foam") and shown.call()[1] == "> -"
		and shown.call()[2] == "Wide Coat" and shown.call()[3] == "P5", "a line a chamber, the active one marked (%s)" % [shown.call()])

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
		{"key": "E", "label": "Use", "accent": &"accent"},
		{"key": "F", "label": "Drop", "accent": &""},
		{"key": "R", "label": "Rotate", "accent": &""},
	], true)
	check(prompts.visible_pill_count() == 2 and prompts.pill_labels() == ["Use", "Drop"], "strictly caps at 2 pills even if 3 passed")
	check(prompts.get_child_count() == base_children, "no per-update child allocation")
	var accent_box := p0.get_theme_stylebox(&"panel") as StyleBoxFlat
	var p1: PanelContainer = prompts.get_child(1)
	var def_box := p1.get_theme_stylebox(&"panel") as StyleBoxFlat
	check(accent_box != null and def_box != null and accent_box != def_box and accent_box.border_color.g > 0.8, "accent uses emerald highlight style")
	check(p1.modulate.a < 1.0, "second pill is subtly dimmed (%.2f)" % p1.modulate.a)

	prompts.set_prompts([{"key": "RMB", "label": "Spray", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "RMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"RMB", "RMB mouse icon highlights right button")
	prompts.set_prompts([{"key": "LMB", "label": "Siphon", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "LMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"LMB", "LMB mouse icon highlights left button")
	prompts.set_prompts([{"key": "MMB", "label": "Action", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "MMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"MMB", "MMB mouse icon highlights middle button")
