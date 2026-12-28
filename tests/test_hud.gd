# tests/run.sh hud
# Strict PEAK minimal HUD: compounding HealthBar, zero-number StorageBar and ChemRow, relic pills/toasts, vignette.
extends TestLib


func _run() -> void:
	var c := await city()
	var p := player(c, Vector3(0, 2.1, 3))
	await wait(0.5)
	p.active = false

	var hud: CanvasLayer = load("res://game/ui/hud.tscn").instantiate()
	hud.player = p
	_root.add_child(hud)
	await step(2)

	print("strict minimal structure")
	for gone: NodePath in [^"ReticlePrompts", ^"TankNumber", ^"Readout", ^"MixBar", ^"Hint"]:
		check(hud.get_node_or_null(gone) == null, "%s removed" % gone)
	var vignette := hud.get_node_or_null(^"Vignette") as ColorRect
	check(vignette != null and vignette.material is ShaderMaterial, "Vignette ColorRect with ShaderMaterial present")
	check(hud.get_node_or_null(^"Crosshair") is Control, "Crosshair Control present")
	check(hud.get_node_or_null(^"Crosshair") is Crosshair, "Crosshair is the authored scene node")
	var bar_stack := hud.get_node_or_null(^"BarStack") as VBoxContainer
	check(bar_stack != null, "BarStack VBoxContainer present")
	if bar_stack != null:
		check(bar_stack.offset_left == 28.0 and bar_stack.offset_bottom == -28.0
			and bar_stack.get_theme_constant(&"separation") == 8,
			"BarStack sits bottom-left at 28/-28 with separation 8")
	var chem_row := hud.get_node_or_null(^"BarStack/ChemRow") as Control
	check(chem_row != null, "BarStack/ChemRow present")
	check(hud.get_node_or_null(^"BarStack/ChemRow/fire") is ChemBadge
		and (hud.get_node(^"BarStack/ChemRow/fire") as Control).custom_minimum_size == Vector2(34, 34),
		"ChemRow holds scene-authored 34x34 ChemBadge instances")
	var storage_bar := hud.get_node_or_null(^"BarStack/StorageBar") as Bar
	check(storage_bar != null, "BarStack/StorageBar Bar present")
	var health_bar := hud.get_node_or_null(^"BarStack/HealthBar") as Bar
	check(health_bar != null, "BarStack/HealthBar Bar present")
	check(hud.get_node_or_null(^"RelicRow") is HFlowContainer, "RelicRow HFlowContainer present")
	check(hud.get_node_or_null(^"Toasts") is VBoxContainer, "Toasts VBoxContainer present")
	check(_numeric_label_texts(hud).is_empty(),
		"zero numeric tank labels anywhere in HUD (%s)" % [_numeric_label_texts(hud)])
	if storage_bar != null:
		check(is_equal_approx(storage_bar.bar_height, 26.0)
			and is_equal_approx(storage_bar.custom_minimum_size.x, 360.0),
			"StorageBar is 360 x 26 px (%s, %.1f)" % [storage_bar.custom_minimum_size, storage_bar.bar_height])
	if health_bar != null:
		check(is_equal_approx(health_bar.bar_height, 38.0)
			and is_equal_approx(health_bar.custom_minimum_size.x, 360.0),
			"HealthBar is 360 x 38 px (%s, %.1f)" % [health_bar.custom_minimum_size, health_bar.bar_height])

	print("compounding health bar")
	if health_bar != null:
		check(is_equal_approx(health_bar.get_segment_fraction(&"alive"), 1.0)
			and is_zero_approx(health_bar.get_segment_fraction(&"injury"))
			and is_zero_approx(health_bar.get_segment_fraction(&"frost"))
			and is_zero_approx(health_bar.get_segment_fraction(&"scorch")),
			"starts alive=1.0, injury/frost/scorch=0.0")
		check(health_bar.get_node_or_null(^"FillLayer") != null
			and health_bar.get_node_or_null(^"OverlayLayer") != null,
			"HealthBar has its static fill/overlay layers")
		var health_children := health_bar.get_child_count()
		p.hurt(40.0)
		await step(2)
		check(is_equal_approx(health_bar.get_segment_fraction(&"injury"), 0.4)
			and is_equal_approx(health_bar.get_segment_fraction(&"alive"), 0.6),
			"hurt 40 -> injury 0.4, alive 0.6 (%.3f, %.3f)"
			% [health_bar.get_segment_fraction(&"injury"), health_bar.get_segment_fraction(&"alive")])
		p.exposure.cold = 0.25
		await step(2)
		check(is_equal_approx(health_bar.get_segment_fraction(&"injury"), 0.4)
			and is_equal_approx(health_bar.get_segment_fraction(&"frost"), 0.25)
			and is_equal_approx(health_bar.get_segment_fraction(&"alive"), 0.35),
			"cold 0.25 composes injury 0.4 / frost 0.25 / alive 0.35 (%.3f, %.3f, %.3f)"
			% [health_bar.get_segment_fraction(&"injury"), health_bar.get_segment_fraction(&"frost"),
				health_bar.get_segment_fraction(&"alive")])
		p.exposure.cold = 0.50
		p.exposure.heat = 0.30
		await step(2)
		var right_sum := health_bar.get_segment_fraction(&"injury") \
			+ health_bar.get_segment_fraction(&"frost") \
			+ health_bar.get_segment_fraction(&"scorch")
		check(is_zero_approx(health_bar.get_segment_fraction(&"alive"))
			and right_sum <= 1.0 + 0.001,
			"overflow clamps alive to 0.0 and right-side sum <= 1.0 (%.3f, %.3f)"
			% [health_bar.get_segment_fraction(&"alive"), right_sum])
		check(health_bar.get_child_count() == health_children,
			"HealthBar child nodes never churn across updates (%d)" % health_bar.get_child_count())
		p.heal_full()
		check(is_equal_approx(health_bar.get_segment_fraction(&"alive"), 1.0)
			and is_zero_approx(health_bar.get_segment_fraction(&"injury"))
			and is_zero_approx(health_bar.get_segment_fraction(&"frost"))
			and is_zero_approx(health_bar.get_segment_fraction(&"scorch")),
			"heal_full restores alive=1.0 and clears injury/frost/scorch")
		check(health_bar._flash_alpha > 0.0 and health_bar._flash_color == Color.WHITE,
			"heal_full triggers a white Dawn flash (%.2f, %s)"
			% [health_bar._flash_alpha, health_bar._flash_color])
		await step(2)
		await wait(0.35)
		var juice := UiJuice.of(health_bar)
		check(juice != null, "HealthBar has a Juice child for feedback beats")
		if juice != null:
			juice._beats.clear()
			for i in 5:
				p.hurt(1.0)
			check(juice._beats.size() == 1,
				"sustained hurt calls within 0.05 s throttle hurt beats (%d)" % juice._beats.size())
		p.hurt(80.0)
		await step(2)
		var alive_color := _segment_color(health_bar, &"alive")
		check(alive_color.r > 0.6 and alive_color.g < 0.45,
			"below 25 effective HP alive segment turns low-health red (%s)" % alive_color)
		var pulse_colors := {}
		var stays_red := true
		for i in 16:
			var col := _segment_color(health_bar, &"alive")
			stays_red = stays_red and col.r > 0.6 and col.g < 0.45
			pulse_colors[col.to_html()] = true
			await wait(0.05)
		check(stays_red, "low-health pulse stays red across samples")
		check(pulse_colors.size() >= 2,
			"below 25 effective HP alive segment pulses between red tones (%d colors)"
			% pulse_colors.size())

	print("heal pulse")
	if health_bar != null:
		p.heal_full()
		await step(2)
		p.hurt(30.0)
		await step(2)
		p.exposure.cold = 0.2
		p.heal(10.0)
		await step(2)
		check(is_equal_approx(p.health, 80.0)
			and is_equal_approx(health_bar.get_segment_fraction(&"injury"), 0.2)
			and is_equal_approx(health_bar.get_segment_fraction(&"frost"), 0.2)
			and is_equal_approx(health_bar.get_segment_fraction(&"alive"), 0.6),
			"hurt 30 then heal 10 updates HealthBar injury 0.2 / frost 0.2 / alive 0.6")
		p.heal(20.0)
		await step(2)
		check(is_equal_approx(p.health, Player.MAX_HEALTH) and is_equal_approx(p.exposure.cold, 0.2),
			"heal to MAX_HEALTH leaves active cold exposure intact")
		p.heal_full()
		await step(2)

	print("zero-number storage bar and chemistry row")
	if storage_bar != null and chem_row != null:
		check(chem_row.get_child_count() == 5, "ChemRow pre-allocates 5 pooled badges (%d)" % chem_row.get_child_count())
		check(storage_bar.get_node_or_null(^"FillLayer") != null
			and storage_bar.get_node_or_null(^"OverlayLayer") != null,
			"StorageBar has its static fill/overlay layers")
		var storage_children := storage_bar.get_child_count()
		empty_tank(p)
		await step(2)
		check(is_zero_approx(_storage_total(storage_bar)),
			"empty tank shows 0.0 fill (%.3f)" % _storage_total(storage_bar))
		check(_visible_chem_kinds(chem_row).is_empty(),
			"empty tank hides every chemistry badge (%s)" % [_visible_chem_kinds(chem_row)])

		p.sprayer.tank.capacity = 300
		stock(p, Mat.FOAM, 60)
		stock(p, Mat.CONCRETE, 90)
		await step(2)
		var segs: Array = storage_bar._segments
		check(segs.size() == 2, "StorageBar shows 2 material segments (%d)" % segs.size())
		if segs.size() == 2:
			var concrete_id := StringName(segs[0]["id"])
			var foam_id := StringName(segs[1]["id"])
			check(concrete_id == StringName("mat_%d" % Mat.CONCRETE),
				"Concrete is sorted first (%s)" % concrete_id)
			check(is_equal_approx(storage_bar.get_segment_fraction(concrete_id), 0.30),
				"Concrete fraction is 0.30 (%.3f)" % storage_bar.get_segment_fraction(concrete_id))
			check(is_equal_approx(storage_bar.get_segment_fraction(foam_id), 0.20),
				"Foam fraction is 0.20 (%.3f)" % storage_bar.get_segment_fraction(foam_id))
			check(is_equal_approx(_storage_total(storage_bar), 0.50),
				"leaves 50%% empty dark track (fill %.3f)" % _storage_total(storage_bar))
			var concrete_color := UiTheme.material_color(Mat.CONCRETE)
			var foam_color := UiTheme.material_color(Mat.FOAM)
			check(segs[0]["color"] == concrete_color and segs[1]["color"] == foam_color,
				"segments use UiTheme material swatches (%s, %s)" % [segs[0]["color"], segs[1]["color"]])
			check(concrete_color != foam_color and concrete_color != Color.WHITE and foam_color != Color.WHITE,
				"Concrete != Foam != pure white")

		var foam_state := p.sprayer.tank.state_of(Mat.FOAM)
		foam_state[&"wetness"] = 0.8
		foam_state[&"temperature"] = 900.0
		foam_state[&"oil"] = 0.2
		await step(2)
		var lit := _visible_chem_kinds(chem_row)
		check(lit.size() == 2 and lit.has(&"fire") and lit.has(&"wet") and not lit.has(&"oil"),
			"wetness 0.8 + heat 900 lights exactly fire and wet, ignoring trace oil (%s)" % [lit])
		for i in 10:
			p.sprayer.changed.emit()
		check(chem_row.get_child_count() == 5,
			"ChemRow never churns its 5 pooled badges (%d)" % chem_row.get_child_count())
		check(storage_bar.get_child_count() == storage_children,
			"StorageBar child nodes never churn across updates (%d)" % storage_bar.get_child_count())

		print("storage ticks, relic row, toasts")
		var ticks0 := storage_bar.tick_count
		check(ticks0 >= 3 and ticks0 <= 11, "base capacity tick_count starts in [3, 11] (%d)" % ticks0)
		p.sprayer.relics.add(&"deep_tank")
		await step(2)
		var ticks1 := storage_bar.tick_count
		check(ticks1 > ticks0 and ticks1 >= 3 and ticks1 <= 11,
			"Deep Tank x1 raises tick_count (%d -> %d)" % [ticks0, ticks1])
		p.sprayer.relics.add(&"deep_tank")
		await step(2)
		var ticks2 := storage_bar.tick_count
		check(ticks2 > ticks1 and ticks2 >= 3 and ticks2 <= 11,
			"Deep Tank x2 raises tick_count (%d -> %d)" % [ticks1, ticks2])
		p.sprayer.tank.capacity = 1_000_000_000_000
		p.sprayer.changed.emit()
		var ticks3 := storage_bar.tick_count
		check(ticks3 > ticks2 and ticks3 >= 3 and ticks3 <= 11,
			"extreme 1e12 capacity clamps tick_count in [3, 11] (%d -> %d)" % [ticks2, ticks3])
		p.sprayer.tank.capacity = 0
		p.sprayer.changed.emit()
		check(is_zero_approx(_storage_total(storage_bar)),
			"capacity 0 guard produces 0.0 fill without error (%.3f)" % _storage_total(storage_bar))

		var relic_row := hud.get_node_or_null(^"RelicRow") as HFlowContainer
		check(relic_row != null and relic_row.get_child_count() == 1,
			"Deep Tank x2 renders 1 relic chip (%d)" % (relic_row.get_child_count() if relic_row else -1))
		if relic_row != null:
			var chip_texts: Array[String] = []
			for l in _labels(relic_row):
				chip_texts.append(l.text)
			check(chip_texts.any(func(t: String) -> bool: return t.contains("Deep Tank \u00d72")),
				"the chip says Deep Tank \u00d72 (%s)" % [chip_texts])
		var toasts := hud.get_node_or_null(^"Toasts") as VBoxContainer
		check(toasts != null and toasts.get_child_count() > 0,
			"a pickup toast spawns (%d)" % (toasts.get_child_count() if toasts else -1))
		var toast: Node = toasts.get_children().back() if toasts != null and toasts.get_child_count() > 0 else null
		if toast != null:
			var toast_texts: Array[String] = []
			for l in _labels(toast):
				toast_texts.append(l.text)
			var deep := Relics.make(&"deep_tank")
			check(toast_texts.any(func(t: String) -> bool: return t.contains(deep.title()))
				and toast_texts.any(func(t: String) -> bool: return t.contains(deep.blurb())),
				"the toast announces the relic title and blurb (%s)" % [toast_texts])
			check(UiJuice.of(toast) != null, "the toast has a Juice child for its pop animation")
			check(_numeric_label_texts(hud).is_empty(),
				"still zero numeric tank labels after relic chips/toasts (%s)" % [_numeric_label_texts(hud)])
			await wait(3.4)
			check(not is_instance_valid(toast) or toast.is_queued_for_deletion(),
				"the toast frees after 3.0 s")
		else:
			await wait(3.4)

		empty_tank(p)
		await step(2)
		check(is_zero_approx(_storage_total(storage_bar)),
			"empty_tank clears all storage segments (%.3f)" % _storage_total(storage_bar))
		check(_visible_chem_kinds(chem_row).is_empty(),
			"empty_tank hides every chemistry badge (%s)" % [_visible_chem_kinds(chem_row)])
		check(chem_row.get_child_count() == 5, "ChemRow still has 5 pooled badges")

	print("vignette")
	if vignette != null:
		var mat := vignette.material as ShaderMaterial
		check(vignette.has_method(&"set_tint") and vignette.has_method(&"get_tint"),
			"Vignette exposes set_tint and get_tint")
		for k: StringName in [&"hurt", &"night_water", &"cold", &"heat", &"fire", &"shock"]:
			vignette.set_tint(k, 0.5)
			check(is_equal_approx(vignette.get_tint(k), 0.5)
				and is_equal_approx(float(mat.get_shader_parameter(k)), 0.5),
				"set_tint tracks %s through get_tint and the shader uniform" % k)
			vignette.set_tint(k, 0.0)
		check(mat.shader.code.contains("0.65"),
			"vignette caps max edge alpha at 0.65")
		p.heal_full()
		p.hurt(30.0)
		await step(2)
		check(is_equal_approx(vignette.get_tint(&"hurt"), 0.3),
			"hurt vignette follows injury/MAX_HEALTH (%.3f)" % vignette.get_tint(&"hurt"))
		p.exposure.cold = 0.4
		p.exposure.heat = 0.25
		await step(2)
		check(is_equal_approx(vignette.get_tint(&"cold"), 0.4)
			and is_equal_approx(vignette.get_tint(&"heat"), 0.25),
			"cold/heat vignettes follow the exposure meters (%.3f, %.3f)"
			% [vignette.get_tint(&"cold"), vignette.get_tint(&"heat")])
		p.heal_full()
		p.chem.burning = 1.0
		p.chem.charged = 1.0
		await step(2)
		check(vignette.get_tint(&"fire") > 0.3 and vignette.get_tint(&"shock") > 0.3,
			"fire/shock vignettes track burning and charged (%.3f, %.3f)"
			% [vignette.get_tint(&"fire"), vignette.get_tint(&"shock")])
		p.chem.burning = 0.0
		p.chem.charged = 0.0
		await step(2)
		check(is_zero_approx(vignette.get_tint(&"fire")) and is_zero_approx(vignette.get_tint(&"shock")),
			"clearing burning/charged clears the fire/shock vignettes")
		p.heal_full()
		p.active = true
		c.flood.level = 10.0
		c.flood.harmful = true
		p.global_position = Vector3(10, 8.5, 5.0)
		p.velocity = Vector3.ZERO
		check(await until(1.0, func() -> bool: return p.state == Player.SWIM),
			"enters swim state in deep water")
		await step(2)
		check(vignette.get_tint(&"night_water") > 0.0,
			"swimming in harmful water -> night_water vignette > 0 (%.2f)" % vignette.get_tint(&"night_water"))
		c.flood.harmful = false
		check(await until(1.0, func() -> bool: return is_zero_approx(vignette.get_tint(&"night_water"))),
			"leaving harmful water clears night_water vignette")

	await _test_end_screen()


func _test_end_screen() -> void:
	print("end screen")
	UiTransitions.reset_for_tests()
	var screen: CanvasLayer = load("res://game/run/end_screen.tscn").instantiate()
	_root.add_child(screen)
	await step(2)
	for path: NodePath in [^"Panel/Box/Title", ^"Panel/Box/Seed", ^"Panel/Box/Same", ^"Panel/Box/New"]:
		check(screen.get_node_or_null(path) != null, "%s preserved" % path)
	var panel := screen.get_node_or_null(^"Panel") as PanelContainer
	var ribbon := screen.get_node_or_null(^"Panel/Box/Ribbon") as TextureRect
	var title := screen.get_node_or_null(^"Panel/Box/Title") as Label
	var seed_label := screen.get_node_or_null(^"Panel/Box/Seed") as Label
	var same := screen.get_node_or_null(^"Panel/Box/Same") as Button
	var new_btn := screen.get_node_or_null(^"Panel/Box/New") as Button
	var scrim := screen.get_node_or_null(^"Scrim") as ColorRect
	check(panel != null and panel.theme == UiTheme.theme(),
		"Panel uses the shared UiTheme.theme()")
	check(ribbon != null and ribbon.texture != null,
		"Ribbon is a TextureRect with the placeholder sprite")
	check(panel != null and panel.get_theme_stylebox(&"panel").bg_color.is_equal_approx(UiTheme.PAPER),
		"Panel uses the paper card stylebox")
	check(scrim != null, "Scrim ColorRect present")
	if scrim != null and panel != null:
		check(scrim.get_parent() == screen and scrim.get_index() < panel.get_index(),
			"Scrim sits behind Panel")
		check(scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"Scrim ignores mouse input")
		check(is_equal_approx(scrim.anchor_right, 1.0) and is_equal_approx(scrim.anchor_bottom, 1.0),
			"Scrim fills the viewport (%s, %s)" % [scrim.anchor_right, scrim.anchor_bottom])
		check(scrim.color.is_equal_approx(Color(0, 0, 0, 0.90)),
			"Scrim uses black at 0.90 alpha (%s)" % scrim.color)
	check(same != null and UiJuice.of(same) != null, "Same has Juice attached")
	check(new_btn != null and UiJuice.of(new_btn) != null, "New has Juice attached")

	screen.show_end(&"died", 42)
	await step(2)
	check(title != null and title.text == "You died.", "died title says You died.")
	check(seed_label != null and seed_label.text == "seed 42", "seed label says seed 42")
	check(ribbon != null and ribbon.modulate == UiTheme.ORANGE,
		"died tint tints the Ribbon orange (%s)" % (ribbon.modulate if ribbon else Color.BLACK))
	check(screen.visible, "show_end makes the screen visible")
	if panel != null:
		check(is_equal_approx(panel.modulate.a, 1.0) and panel.scale.is_equal_approx(Vector2.ONE),
			"headless show_end snaps Panel to full opacity and scale 1.0 (%s, %s)"
			% [panel.modulate.a, panel.scale])

	screen.show_end(&"won", 7)
	var events: Array[bool] = []
	screen.again.connect(func(same_seed: bool) -> void: events.append(same_seed))
	if same != null:
		same.pressed.emit()
		await step(2)
		check(events == [true] and title != null and title.text == "Dawn. The rescue came."
			and seed_label != null and seed_label.text == "seed 7",
			"repeated show_end updates text and Same emits again(true) exactly once (%s)" % [events])
	check(ribbon != null and ribbon.modulate == UiTheme.GOLD,
		"won tint tints the Ribbon gold (%s)" % (ribbon.modulate if ribbon else Color.BLACK))

	if scrim != null:
		UiTransitions.force_enabled = true
		screen.show_end(&"won", 7)
		await wait(0.35)
		check(scrim.color.a > 0.4,
			"force-enabled show_end animates scrim alpha past 0.4 after 0.35 s (%.3f)" % scrim.color.a)
	else:
		check(false, "force-enabled show_end animates the scrim")
	UiTransitions.reset_for_tests()
	screen.queue_free()
	await step(2)


func _labels(node: Node) -> Array[Label]:
	var out: Array[Label] = []
	if node == null:
		return out
	for child in node.get_children():
		if child is Label:
			out.append(child as Label)
		out.append_array(_labels(child))
	return out


func _numeric_label_texts(node: Node) -> Array[String]:
	var rx := RegEx.new()
	rx.compile("^\\s*-?[0-9]")
	var bad: Array[String] = []
	for l in _labels(node):
		if rx.search(l.text) != null:
			bad.append(l.text)
	return bad


func _segment_color(bar: Bar, id: StringName) -> Color:
	for seg in bar._segments:
		if StringName(seg["id"]) == id:
			return seg["color"] as Color
	return Color(0, 0, 0, 0)


func _storage_total(bar: Bar) -> float:
	var total := 0.0
	for seg in bar._segments:
		total += bar.get_segment_fraction(StringName(seg["id"]))
	return total


func _visible_chem_kinds(chem_row: Control) -> Array[StringName]:
	var out: Array[StringName] = []
	for child in chem_row.get_children():
		var c := child as Control
		if c != null and c.visible:
			out.append(c.name)
	return out
