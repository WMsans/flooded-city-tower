extends CanvasLayer
## What is said when a run ends: how, the seed, and the two ways to go again.

signal again(same_seed: bool)

const SAYS := {&"won": "Dawn. The rescue came.", &"died": "You died."}


func _ready() -> void:
	$Scrim.color = Color(UiTheme.INK, 0.48)
	var panel := $Panel as PanelContainer
	panel.theme = UiTheme.theme()
	panel.add_theme_stylebox_override(&"panel", UiTheme.panel())
	($Panel/Box as VBoxContainer).add_theme_constant_override(&"separation", 12)
	var title := $Panel/Box/Title as Label
	title.add_theme_font_size_override(&"font_size", 26)
	title.add_theme_color_override(&"font_color", UiTheme.TEXT)
	var seed_label := $Panel/Box/Seed as Label
	seed_label.add_theme_font_size_override(&"font_size", 14)
	seed_label.add_theme_color_override(&"font_color", UiTheme.TEXT_MUTED)
	var same := $Panel/Box/Same as Button
	var new_btn := $Panel/Box/New as Button
	same.pressed.connect(func() -> void: again.emit(true))
	new_btn.pressed.connect(func() -> void: again.emit(false))
	UiFeedback.attach_button(same)
	UiFeedback.attach_button(new_btn)


func show_end(how: StringName, run_seed: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Panel/Box/Title.text = SAYS.get(how, String(how))
	$Panel/Box/Seed.text = "seed %d" % run_seed
	visible = true
	UiTransitions.tween_enter_panel($Panel, $Scrim)
