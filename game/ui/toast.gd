class_name RelicToast
extends PanelContainer
## Paper pickup toast with a tier-color top band, title and blurb.

@onready var _title: Label = $Box/Title
@onready var _blurb: Label = $Box/Blurb

var _relic: Relic = null


func _ready() -> void:
	if _relic != null:
		_apply()


func setup(r: Relic) -> void:
	_relic = r
	add_theme_stylebox_override(&"panel", UiTheme.toast(r.color()))
	if _title != null:
		_apply()


func _apply() -> void:
	_title.add_theme_color_override(&"font_color", UiTheme.BROWN)
	_blurb.add_theme_color_override(&"font_color", UiTheme.TEXT_MUTED_ON_PAPER)
	_title.text = _relic.title()
	_blurb.text = _relic.blurb()
