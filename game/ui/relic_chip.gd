class_name RelicChip
extends PanelContainer
## Cream paper relic tag with a tier-color swatch and title/stack label.

@onready var _swatch: ColorRect = $Margin/Row/Swatch
@onready var _label: Label = $Margin/Row/Label

var _relic: Relic = null


func _ready() -> void:
	if _relic != null:
		_apply()


func setup(r: Relic) -> void:
	_relic = r
	add_theme_stylebox_override(&"panel", UiTheme.chip())
	if _swatch != null:
		_apply()


func _apply() -> void:
	_swatch.color = _relic.color()
	_label.add_theme_color_override(&"font_color", UiTheme.BROWN)
	_label.text = _relic.title() if _relic.stacks == 1 else "%s \u00d7%d" % [_relic.title(), _relic.stacks]
