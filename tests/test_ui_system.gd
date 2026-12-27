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
	check(panel.border_width_left == 3 and panel.border_color == UiTheme.INK
		and panel.shadow_offset == Vector2(0, 3), "panel has a 3 px ink rim and a hard bottom shadow")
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
	check(is_equal_approx(scrim.color.a, 0.48), "and snaps the scrim to 0.48 (%s)" % scrim.color.a)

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
