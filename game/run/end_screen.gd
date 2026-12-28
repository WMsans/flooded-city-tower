extends CanvasLayer
## What is said when a run ends: how, the seed, and the two ways to go again.

signal again(same_seed: bool)

const SAYS := {&"won": "Dawn. The rescue came.", &"died": "You died."}


func _ready() -> void:
	$Scrim.color = Color(0, 0, 0, UiTransitions.SCRIM_ALPHA)
	var panel := $Panel as PanelContainer
	panel.theme = UiTheme.theme()
	panel.add_theme_stylebox_override(&"panel", UiTheme.panel())
	var header := $Panel/Box/Header as Label
	header.add_theme_color_override(&"font_color", UiTheme.TEXT_MUTED_ON_PAPER)
	var title := $Panel/Box/Title as Label
	title.add_theme_color_override(&"font_color", UiTheme.TEXT_ON_PAPER)
	var seed_label := $Panel/Box/Seed as Label
	seed_label.add_theme_color_override(&"font_color", UiTheme.TEXT_MUTED_ON_PAPER)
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
	($Panel/Box/Ribbon as TextureRect).modulate = UiTheme.GOLD if how == &"won" else UiTheme.ORANGE
	visible = true
	UiTransitions.tween_enter_panel($Panel, $Scrim)
