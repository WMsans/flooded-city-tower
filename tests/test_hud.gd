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
	check(hud.get_node_or_null(^"HealthBar") is ProgressBar, "HealthBar ProgressBar present")
	check(hud.get_node_or_null(^"GripArc") is Control, "GripArc Control present")
	check(hud.get_node_or_null(^"Vignette") is ColorRect, "Vignette ColorRect present")
	check(hud.get_child_count() == 10, "HUD holds Crosshair, ReticlePrompts, Readout, number, bar, relic row, toasts, HealthBar, GripArc, Vignette (%d)" % hud.get_child_count())
	if prompts == null:
		return

	print("readout")
	var readout := hud.get_node(^"Readout") as RichTextLabel
	var shown := func() -> PackedStringArray: return readout.get_parsed_text().split("\n")
	check(shown.call() == PackedStringArray(["-"]), "an empty tank (%s)" % [shown.call()])
	c.world.build_box(Transform3D(Basis(), Vector3(0, 3.5, 0)), Vector3(1, 1.5, 0.5), Mat.FOAM, true)
	await settle(c.world)
	p.look_at_point(Vector3(0, 3.6, 0.5))
	check(p.sprayer.siphon_once() + p.sprayer.siphon_once() > 0, "a siphon draws")
	await step(2)
	var full := p.sprayer.tank
	check(shown.call()[0] == "Foam", "shows the material there is most of (%s)" % [shown.call()])
	full.state_of(Mat.FOAM)[&"wetness"] = 0.8
	full.state_of(Mat.FOAM)[&"temperature"] = 900.0
	full.state_of(Mat.FOAM)[&"oil"] = 0.2
	await step(2)
	check(shown.call()[0] == "Foam \u2022 \u2022" and readout.text.count("[color=") == 2,
		"a coloured dot for heat and for wet, none for a trace of oil (%s)" % readout.text)
	check(ThemeDB.fallback_font.has_char(0x2022), "and the font has the dot")
	stock(p, Mat.CONCRETE, full.total() + 5)
	await step(2)
	check(shown.call()[0].begins_with("Concrete"), "the material there is most of is shown (%s)" % [shown.call()])

	print("tank number, mix bar, relics, toast")
	check(Num.short(999) == "999" and Num.short(1000) == "1.0K" and Num.short(1500) == "1.5K" and Num.short(2_000_000) == "2.0M"
		and Num.short(3_000_000_000) == "3.0B" and Num.short(300 << 40).ends_with("B"), "Num.short")
	var number := hud.get_node(^"TankNumber") as Label
	await wait(0.6)
	check(number.text == Num.short(p.sprayer.tank.total()), "the number is the tank's total (%s)" % number.text)
	var bar := hud.get_node(^"MixBar") as HBoxContainer
	check(bar.get_child_count() == p.sprayer.tank.held.size() and bar.get_child_count() == 2, "a segment for each material held (%d)" % bar.get_child_count())
	var ratio := (bar.get_child(0) as Control).size_flags_stretch_ratio / (bar.get_child(1) as Control).size_flags_stretch_ratio
	var held: Array = p.sprayer.tank.held.keys()
	check(is_equal_approx(ratio, float(p.sprayer.tank.amount_of(held[0])) / float(p.sprayer.tank.amount_of(held[1]))), "wide as its share (%.2f)" % ratio)
	p.sprayer.relics.add(&"deep_tank")
	p.sprayer.relics.add(&"deep_tank")
	await step(2)
	var row := hud.get_node(^"RelicRow") as HBoxContainer
	check(row.get_child_count() == 1 and (row.get_child(0) as Label).text == "Deep Tank \u00d72", "the relic row says Deep Tank \u00d72 (%s)" % [row.get_children().map(func(l: Label) -> String: return l.text)])
	var toasts := hud.get_node(^"Toasts") as VBoxContainer
	var deep := Relics.make(&"deep_tank")
	var toast := toasts.get_children().back() as Label
	check(toast != null and toast.text.contains(deep.title()) and toast.text.contains(deep.blurb()), "a pickup is announced")
	await wait(3.2)
	check(not is_instance_valid(toast) or toast.is_queued_for_deletion(), "and the toast goes after 3 s")
	await step(2)
	check(number.text == Num.short(p.sprayer.tank.total()), "the number follows a bigger tank (%s)" % number.text)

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

	print("health bar, grip arc, vignette")
	var health_bar := hud.get_node_or_null(^"HealthBar") as ProgressBar
	check(health_bar != null, "HealthBar present")
	if health_bar != null:
		check(is_equal_approx(health_bar.min_value, 0.0) and is_equal_approx(health_bar.max_value, 100.0), "HealthBar range is 0..100")
		check(is_equal_approx(health_bar.value, 100.0), "HealthBar starts at 100 (%.1f)" % health_bar.value)
		p.hurt(40.0)
		await step(2)
		check(is_equal_approx(health_bar.value, 60.0), "health 60 -> HealthBar.value == 60 (%.1f)" % health_bar.value)
		p.hurt(40.0)
		await step(2)
		var fill := health_bar.get_theme_stylebox(&"fill") as StyleBoxFlat
		check(fill != null and fill.bg_color.r > 0.6 and fill.bg_color.g < 0.35, "HealthBar turns red below 25 HP")
		p.heal_full()
		await step(2)
		check(is_equal_approx(health_bar.value, 100.0), "heal_full restores HealthBar.value to 100")

	var grip_arc := hud.get_node_or_null(^"GripArc") as Control
	check(grip_arc != null, "GripArc present")
	if grip_arc != null:
		p.grip = Player.GRIP
		p.state = Player.WALK
		await step(2)
		check(not grip_arc.visible, "grounded full grip -> GripArc.visible == false")
		p.grip = Player.GRIP * 0.5
		await step(2)
		check(grip_arc.visible, "partial grip -> GripArc.visible == true")
		p.grip = Player.GRIP
		await step(2)
		check(not grip_arc.visible, "restored full grip -> GripArc.visible == false")
		c.world.build_box(Transform3D(Basis(), Vector3(10, 5.0, -1.0)), Vector3(1.5, 3.0, 1.0), Mat.BRICK, true)
		await settle(c.world)
		p.global_position = Vector3(10, 2.1, 1.0)
		p.velocity = Vector3.ZERO
		p.look_at_point(Vector3(10, 3.0, 0.0))
		p.intent = {"move": Vector2(0, -1)}
		check(await until(1.5, func() -> bool: return p.state == Player.CLIMB), "climbs brick wall")
		await step(2)
		check(grip_arc.visible, "climbing -> GripArc.visible == true")
		p.intent = {}
		p.state = Player.WALK

	var vignette := hud.get_node_or_null(^"Vignette") as ColorRect
	check(vignette != null, "Vignette present")
	if vignette != null:
		var mat := vignette.material as ShaderMaterial
		check(mat != null, "Vignette uses a ShaderMaterial")
		check(vignette.has_method(&"set_tint"), "Vignette exposes set_tint")
		for k: StringName in [&"hurt", &"night_water", &"cold", &"heat", &"fire", &"shock"]:
			vignette.set_tint(k, 0.5)
			check(is_equal_approx(float(mat.get_shader_parameter(k)), 0.5), "set_tint sets %s uniform" % k)
			vignette.set_tint(k, 0.0)
		c.flood.level = 10.0
		c.flood.harmful = true
		p.global_position = Vector3(10, 8.5, 5.0)
		p.velocity = Vector3.ZERO
		check(await until(1.0, func() -> bool: return p.state == Player.SWIM), "enters swim state in deep water")
		await step(2)
		check(float(mat.get_shader_parameter(&"night_water")) > 0.0,
			"swimming in harmful water -> vignette night_water amount > 0 (%.2f)" % float(mat.get_shader_parameter(&"night_water")))
		c.flood.harmful = false
		check(await until(1.0, func() -> bool: return is_zero_approx(float(mat.get_shader_parameter(&"night_water")))),
			"leaving harmful water clears night_water vignette")
