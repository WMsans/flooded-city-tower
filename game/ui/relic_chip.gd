class_name RelicChip
extends PanelContainer
## Cream paper relic tag with a tier-color swatch and title/stack label.

signal remove_requested(r: Relic)

@onready var _swatch: ColorRect = $Margin/Row/Swatch
@onready var _label: Label = $Margin/Row/Label

var _relic: Relic = null
var _removable := false
var _hover := false


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	if _relic != null:
		_apply()


func setup(r: Relic) -> void:
	_relic = r
	add_theme_stylebox_override(&"panel", UiTheme.chip())
	if _swatch != null:
		_apply()


## Whether a left click asks the owner to drop the relic, and shows the hand cursor and hover hint.
func set_removable(on: bool) -> void:
	if _removable == on:
		return
	_removable = on
	_hover = false
	mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
	tooltip_text = "Click to remove" if on else ""
	_apply()


func _gui_input(e: InputEvent) -> void:
	if not _removable:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		remove_requested.emit(_relic)


func _on_mouse_entered() -> void:
	if _removable:
		_hover = true
		_apply()


func _on_mouse_exited() -> void:
	if _hover:
		_hover = false
		_apply()


func _apply() -> void:
	if _relic == null or _swatch == null or _label == null:
		return
	_swatch.color = _relic.color()
	_label.add_theme_color_override(&"font_color", UiTheme.BROWN)
	_label.text = _relic.title() if _relic.stacks == 1 else "%s \u00d7%d" % [_relic.title(), _relic.stacks]
	modulate = Color(1.0, 0.82, 0.82) if _hover else Color.WHITE
