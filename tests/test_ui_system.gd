# tests/run.sh ui_system
# The self-contained PEAK UI system foundation: theme, spring, juice, transitions, feedback profiles.
extends TestLib

const KINDS: Array[StringName] = [
	&"hurt", &"dawn_heal", &"siphon", &"spray", &"relic_pickup", &"hover", &"activate",
]
const DT := 1.0 / 60.0


class FlashProbe extends Control:
	var flashes: Array = []

	func flash(color: Color, duration: float) -> void:
		flashes.append([color, duration])


class GlyphProbe extends Control:
	var drew := false

	func _draw() -> void:
		for kind in [&"injury", &"frost", &"scorch", &"fire", &"wet", &"oil", &"charge"]:
			UiTheme.draw_icon(self, kind, Vector2(16, 16), 20.0)
		drew = true


func _run() -> void:
	_test_theme()
	_test_material_colors()
	_test_spring()
	_test_juice()
	_test_juice_process_gate()
	_test_transitions()
	_test_feedback()
	_test_attach_button()
	_test_bar()
	await _test_icons()
	_test_no_autoload()


func _test_theme() -> void:
	print("theme")
	var first := UiTheme.theme()
	check(first == UiTheme.theme(), "theme() returns the same cached instance")
	check(first.has_stylebox(&"panel", &"PanelContainer"), "PanelContainer has a panel stylebox")
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		check(first.has_stylebox(state, &"Button"), "Button has a %s stylebox" % state)
	check(first.has_color(&"font_color", &"Label"), "Label has a font color")
	var panel := UiTheme.panel()
	check(panel.border_width_left == 0 and panel.bg_color == UiTheme.PAPER
		and panel.shadow_offset == Vector2(0, 8) and panel.shadow_size == 12
		and panel.corner_radius_top_left == 12,
		"panel is a borderless soft-shadowed paper card")
	check(UiTheme.font() != null and UiTheme.font() is Font
		and UiTheme.theme().default_font == UiTheme.font(),
		"UiTheme bundles and applies the Daruma Drop One font")
	check(UiTheme.CREAM == Color("#dedbc2") and UiTheme.TEAL == Color("#1a444d")
		and UiTheme.LIME == Color("#59c700") and UiTheme.LIME_ACCENT == Color("#bded1c"),
		"PEAK palette tokens are defined")
	check(UiTheme.chip() != null and UiTheme.toast(UiTheme.ACCENT) != null, "chip and toast builders return styleboxes")


func _test_material_colors() -> void:
	print("material swatches")
	var covered := true
	for id in 25:
		if not UiTheme.MAT_COLORS.has(id):
			covered = false
	check(covered and UiTheme.MAT_COLORS.size() == 25, "MAT_COLORS covers all 25 Mat ids")
	var ids: Array[int] = [Mat.RUBBLE, Mat.CONCRETE, Mat.FOAM, Mat.TIMBER, Mat.RUBBER]
	var colors: Array[Color] = []
	for id in ids:
		colors.append(UiTheme.material_color(id))
	var distinct := true
	for i in colors.size():
		if colors[i] == Color.WHITE:
			distinct = false
		for j in range(i + 1, colors.size()):
			if colors[i] == colors[j]:
				distinct = false
	check(distinct, "RUBBLE, CONCRETE, FOAM, TIMBER and RUBBER are distinct and not white")


func _test_spring() -> void:
	print("spring")
	var spring := UiSpring.new(1.0)
	spring.value = 0.0
	for i in 60:
		spring.step(DT)
	check(absf(spring.value - 1.0) < 0.01, "a kick settles within 0.01 of rest after 1 s (%.4f)" % spring.value)
	var stalled := UiSpring.new(1.0)
	stalled.value = 0.0
	stalled.step(5.0)
	check(stalled.value >= stalled.rest - stalled.max_offset and stalled.value <= stalled.rest + stalled.max_offset,
		"a 5 s stalled frame stays bounded (%.3f)" % stalled.value)


func _test_juice() -> void:
	print("juice")
	var ctrl := Control.new()
	ctrl.size = Vector2(100, 40)
	_root.add_child(ctrl)
	var juice := UiJuice.attach(ctrl)
	var again := UiJuice.attach(ctrl)
	check(juice == again and ctrl.get_node_or_null(^"Juice") == juice and ctrl.get_children().size() == 1,
		"attach() is idempotent with one Juice child")
	juice.juice_up(0.12, deg_to_rad(4.0))
	juice.advance(0.03)
	check(ctrl.scale != Vector2.ONE, "a beat perturbs the control's scale (%s)" % ctrl.scale)
	check(ctrl.pivot_offset == Vector2(50, 20), "the pivot is the control's centre (%s)" % ctrl.pivot_offset)
	juice.advance(0.35)
	check(ctrl.scale.is_equal_approx(Vector2.ONE), "the scale returns to one after the beat (%s)" % ctrl.scale)
	ctrl.queue_free()


func _test_juice_process_gate() -> void:
	print("juice process gate")
	UiTransitions.reset_for_tests()
	var ctrl := Control.new()
	ctrl.size = Vector2(100, 40)
	_root.add_child(ctrl)
	var juice := UiJuice.attach(ctrl)
	juice.juice_up(0.12, deg_to_rad(4.0))
	juice._process(DT)
	check(ctrl.scale == Vector2.ONE and is_zero_approx(ctrl.rotation),
		"_process leaves the parent untouched under --headless (%s, %.3f)" % [ctrl.scale, ctrl.rotation])
	UiTransitions.force_enabled = true
	juice._process(DT)
	check(ctrl.scale != Vector2.ONE, "_process animates when transitions are force-enabled (%s)" % ctrl.scale)
	UiTransitions.reset_for_tests()
	ctrl.queue_free()


func _test_transitions() -> void:
	print("transitions")
	UiTransitions.reset_for_tests()
	var node := Control.new()
	_root.add_child(node)
	check(UiTransitions.is_enabled(node) == false, "transitions are off under --headless")
	UiTransitions.force_enabled = true
	check(UiTransitions.is_enabled(node) == true, "force_enabled turns transitions on")
	UiTransitions.reset_for_tests()
	check(UiTransitions.is_enabled(node) == false, "reset_for_tests restores the headless default")
	node.queue_free()

	var panel := Control.new()
	panel.position = Vector2(10, 20)
	_root.add_child(panel)
	var scrim := ColorRect.new()
	scrim.color = Color(0, 0, 0, 0)
	_root.add_child(scrim)
	var tween := UiTransitions.tween_enter_panel(panel, scrim)
	check(tween == null, "tween_enter_panel returns null when transitions are off")
	check(panel.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(panel.modulate.a, 1.0),
		"and snaps the panel to full size and opacity")
	check(is_equal_approx(scrim.color.a, 0.90), "and snaps the scrim to 0.90 (%s)" % scrim.color.a)

	UiTransitions.force_enabled = true
	panel.position = Vector2(10, 20)
	var tween_on := UiTransitions.tween_enter_panel(panel)
	check(tween_on != null, "tween_enter_panel returns a tween when enabled")
	check(is_equal_approx(panel.position.y, 20.0 - 40.0), "the panel starts 40 px above its rest (%s)" % panel.position)
	check(panel.scale.is_equal_approx(Vector2(0.86, 0.86)), "the panel starts scaled to 0.86 (%s)" % panel.scale)
	check(is_zero_approx(panel.modulate.a), "the panel starts transparent")
	if tween_on != null:
		tween_on.kill()
	UiTransitions.reset_for_tests()
	panel.queue_free()
	scrim.queue_free()


func _test_feedback() -> void:
	print("feedback")
	for kind in KINDS:
		var beat := UiFeedback.profile(kind)
		check(beat != null and beat is UiFeedbackProfile, "profile &%s loads" % kind)
	var ctrl := Control.new()
	_root.add_child(ctrl)
	UiJuice.attach(ctrl)
	UiFeedback.play(&"hurt", ctrl)
	var juice := UiJuice.of(ctrl)
	juice.advance(0.03)
	check(absf(juice.scale_value() - 1.0) > 0.01, "play(&\"hurt\") kicks the target's juice (%.3f)" % juice.scale_value())
	ctrl.queue_free()

	var freed := Control.new()
	freed.free()
	UiFeedback.play(&"hurt", freed)
	check(not is_instance_valid(freed), "play on a freed control is a clean no-op")

	var probe := FlashProbe.new()
	_root.add_child(probe)
	UiFeedback.play(&"dawn_heal", probe)
	check(probe.flashes.size() == 1 and probe.flashes[0][0] == Color.WHITE
		and is_equal_approx(probe.flashes[0][1], 0.4),
		"dawn_heal flashes white for 0.40 s (%s)" % [probe.flashes])
	probe.queue_free()


func _test_attach_button() -> void:
	print("attach_button")
	var btn := Button.new()
	_root.add_child(btn)
	UiFeedback.attach_button(btn)
	UiFeedback.attach_button(btn)
	var juice := UiJuice.of(btn)
	check(juice != null, "attach_button attaches a Juice")
	check(btn.get_children().size() == 1, "attach_button is idempotent: one child (%d)" % btn.get_children().size())
	check(btn.pressed.get_connections().size() == 1 and btn.mouse_entered.get_connections().size() == 1
		and btn.button_down.get_connections().size() == 1 and btn.button_up.get_connections().size() == 1,
		"attach_button wires each signal once")
	if juice != null:
		btn.button_down.emit()
		check(is_equal_approx(juice.scale_spring.rest, 0.94), "button_down lowers rest to 0.94 (%.2f)" % juice.scale_spring.rest)
		btn.button_up.emit()
		check(is_equal_approx(juice.scale_spring.rest, 1.0), "button_up restores rest to 1.0 (%.2f)" % juice.scale_spring.rest)
	btn.queue_free()


func _test_bar() -> void:
	print("bar")
	UiTransitions.reset_for_tests()
	var bar: Bar = load("res://game/ui/system/bar.tscn").instantiate()
	bar.size = Vector2(280, 30)
	_root.add_child(bar)
	var base_children := bar.get_child_count()
	check(base_children == 2 and bar.get_node_or_null(^"FillLayer") != null
		and bar.get_node_or_null(^"OverlayLayer") != null,
		"bar.tscn authors its two static layers")
	check(base_children == 2, "Bar builds two static internal layers (%d)" % base_children)
	for i in 20:
		var count := i % 4 + 1
		var varied: Array[Dictionary] = []
		for j in count:
			varied.append({
				"id": StringName("s%d" % j),
				"fraction": 0.1 * float(j + 1),
				"color": UiTheme.ACCENT,
				"side": &"left" if j % 2 == 0 else &"right",
			})
		bar.set_segments(varied)
	check(bar.get_child_count() == base_children,
		"set_segments never adds or removes child nodes (%d)" % bar.get_child_count())

	var inner_w := bar.size.x
	var health: Array[Dictionary] = [
		{"id": &"alive", "fraction": 0.55, "color": UiTheme.HEALTH_OK_TOP, "side": &"left"},
		{"id": &"injury", "fraction": 0.25, "color": UiTheme.INJURY_A, "side": &"right",
			"striped": true, "icon": &"injury"},
		{"id": &"frost", "fraction": 0.20, "color": UiTheme.FROST_TOP, "side": &"right",
			"icon": &"frost"},
	]
	bar.set_segments(health)
	check(not UiTransitions.is_enabled(bar), "bar transitions are off under --headless")
	check(is_equal_approx(bar.get_segment_fraction(&"alive"), 0.55),
		"headless set_segments snaps alive to 0.55 (%.4f)" % bar.get_segment_fraction(&"alive"))
	check(is_equal_approx(bar.get_target_fraction(&"alive"), 0.55),
		"get_target_fraction returns the clamped target (%.4f)" % bar.get_target_fraction(&"alive"))
	var alive_rect := bar.get_segment_rect(&"alive")
	check(is_equal_approx(alive_rect.position.x, 0.0)
		and is_equal_approx(alive_rect.size.x, 0.55 * inner_w),
		"alive starts at x = 0 with width 0.55 * inner_w (%s)" % alive_rect)
	var injury_rect := bar.get_segment_rect(&"injury")
	check(is_equal_approx(injury_rect.end.x, inner_w),
		"injury touches the right edge (%s)" % injury_rect)
	var frost_rect := bar.get_segment_rect(&"frost")
	check(is_equal_approx(frost_rect.end.x, injury_rect.position.x)
		and is_equal_approx(frost_rect.size.x, 0.20 * inner_w),
		"frost sits flush immediately left of injury (%s vs %s)" % [frost_rect, injury_rect])

	var overflow: Array[Dictionary] = [
		{"id": &"alive", "fraction": 0.0, "color": UiTheme.HEALTH_OK_TOP, "side": &"left"},
		{"id": &"injury", "fraction": 0.70, "color": UiTheme.INJURY_A, "side": &"right", "striped": true},
		{"id": &"frost", "fraction": 0.50, "color": UiTheme.FROST_TOP, "side": &"right"},
		{"id": &"scorch", "fraction": 0.30, "color": UiTheme.SCORCH_TOP, "side": &"right"},
	]
	bar.set_segments(overflow)
	var rects: Array[Rect2] = [
		bar.get_segment_rect(&"injury"),
		bar.get_segment_rect(&"frost"),
		bar.get_segment_rect(&"scorch"),
	]
	var inside := true
	var non_overlapping := true
	var non_negative := true
	for i in rects.size():
		var r := rects[i]
		if r.position.x < -0.001 or r.end.x > inner_w + 0.001 or r.end.x < -0.001:
			inside = false
		if r.size.x < -0.001:
			non_negative = false
		if i > 0 and r.end.x > rects[i - 1].position.x + 0.001:
			non_overlapping = false
	check(inside, "overflowing right segments clamp inside [0, inner_w] (%s)" % [rects])
	check(non_overlapping, "overflowing right segments do not overlap (%s)" % [rects])
	check(non_negative and is_equal_approx(rects[0].end.x, inner_w),
		"overflowing right segments have non-negative widths and injury still touches the right edge")

	var full: Array[Dictionary] = [
		{"id": &"alive", "fraction": 1.0, "color": UiTheme.HEALTH_OK_TOP, "side": &"left"},
	]
	bar.set_segments(full)
	check(is_equal_approx(bar.get_segment_fraction(&"alive"), 1.0),
		"alive starts at rest at 1.0 before easing")
	UiTransitions.force_enabled = true
	var half: Array[Dictionary] = [
		{"id": &"alive", "fraction": 0.5, "color": UiTheme.HEALTH_OK_TOP, "side": &"left"},
	]
	bar.set_segments(half)
	bar._process(DT)
	bar._process(DT)
	var intermediate := bar.get_segment_fraction(&"alive")
	check(intermediate > 0.5 and intermediate < 1.0,
		"alive eases smoothly between 0.5 and 1.0 after two frames (%.4f)" % intermediate)
	for i in 28:
		bar._process(DT)
	var settled := bar.get_segment_fraction(&"alive")
	check(absf(settled - 0.5) < 0.05,
		"alive converges near 0.5 after 0.5 s (%.4f)" % settled)

	bar.tick_count = -7
	check(bar.tick_count == 0, "tick_count clamps negative values to zero (%d)" % bar.tick_count)
	bar.tick_count = 3
	check(bar.tick_count == 3, "tick_count keeps non-negative values (%d)" % bar.tick_count)
	bar.flash(Color.WHITE, 0.4)
	check(bar._flash_alpha > 0.0, "flash activates (%s)" % bar._flash_alpha)
	for i in 12:
		bar._process(DT)
	check(bar._flash_alpha > 0.0 and bar._flash_alpha < 1.0,
		"flash decays after 0.2 s (%.3f)" % bar._flash_alpha)
	for i in 24:
		bar._process(DT)
	check(is_zero_approx(bar._flash_alpha),
		"flash decays back to 0.0 after 0.4 s (%.3f)" % bar._flash_alpha)
	UiTransitions.reset_for_tests()
	bar.queue_free()


func _test_icons() -> void:
	print("icons")
	var probe := GlyphProbe.new()
	probe.size = Vector2(32, 32)
	_root.add_child(probe)
	probe.queue_redraw()
	await process_frame
	await process_frame
	check(probe.drew, "draw_icon renders all seven glyph kinds")
	probe.queue_free()


func _test_no_autoload() -> void:
	print("project")
	var text := FileAccess.get_file_as_string("res://project.godot")
	check(not text.contains("[autoload]"), "project.godot contains no [autoload] section")
