class_name KeyPrompt
extends HBoxContainer
## Single PEAK Field-Guide keycap + short action verb with UiSpring pop-in/out and UiJuice feedback.

const SHOW_STIFFNESS := 460.0
const SHOW_DAMPING := 28.0
const MIN_SCALE := 0.82
const DIM_ALPHA := 0.55
const PRESS_FLASH_TIME := 0.14

@onready var _keycap: PanelContainer = $KeyCap
@onready var _key_label: Label = $KeyCap/KeyLabel
@onready var _verb_label: Label = $VerbLabel

var _id: StringName = &""
var _action: StringName = &""
var _active := false
var _dimmed := false
var _show_spring := UiSpring.new(0.0)
var _press_flash := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if theme == null:
		theme = UiTheme.theme()
	_show_spring.stiffness = SHOW_STIFFNESS
	_show_spring.damping = SHOW_DAMPING
	_keycap.add_theme_stylebox_override(&"panel", UiTheme.keycap())
	_key_label.add_theme_color_override(&"font_color", UiTheme.BROWN)
	_verb_label.add_theme_color_override(&"font_color", UiTheme.CREAM)
	UiJuice.attach(_keycap)
	visible = false
	modulate.a = 0.0


func is_active() -> bool:
	return _active


func prompt_id() -> StringName:
	return _id


func action_name() -> StringName:
	return _action


func show_value() -> float:
	return clampf(_show_spring.value, 0.0, 1.0)


func bind(id: StringName, action: StringName, key_text: String, verb: String, dimmed := false) -> void:
	var appeared := not _active or _id != id
	var changed := _key_label.text != key_text or _verb_label.text != verb
	_id = id
	_action = action
	_active = true
	_dimmed = dimmed
	_key_label.text = key_text
	_verb_label.text = verb
	_show_spring.rest = 1.0
	visible = true
	if (appeared or changed) and UiTransitions.is_enabled(self):
		UiFeedback.play(&"prompt_pop", _keycap)


func deactivate() -> void:
	_active = false
	_show_spring.rest = 0.0


func notify_pressed() -> void:
	if not _active:
		return
	_press_flash = PRESS_FLASH_TIME
	if UiTransitions.is_enabled(self):
		UiFeedback.play(&"activate", _keycap)


func step_visual(dt: float) -> void:
	if not UiTransitions.is_enabled(self):
		_show_spring.value = _show_spring.rest
		_show_spring.velocity = 0.0
		_press_flash = 0.0
	else:
		_show_spring.step(dt)
		_press_flash = maxf(_press_flash - dt, 0.0)
	var show_t := clampf(_show_spring.value, 0.0, 1.0)
	if not _active and show_t <= 0.01:
		visible = false
		modulate.a = 0.0
		_id = &""
		_action = &""
		_keycap.modulate = Color.WHITE
		return
	visible = true
	pivot_offset = size * 0.5
	scale = Vector2.ONE * lerpf(MIN_SCALE, 1.0, show_t)
	modulate.a = show_t * (DIM_ALPHA if _dimmed else 1.0)
	var flash_t := clampf(_press_flash / PRESS_FLASH_TIME, 0.0, 1.0)
	_keycap.modulate = Color.WHITE.lerp(UiTheme.LIME_ACCENT, flash_t * 0.75)
