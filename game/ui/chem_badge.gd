class_name ChemBadge
extends Control
## PEAK cream rounded-square chemistry tile with a colored state icon.

@export var kind: StringName = &"fire"


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(34, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var tile := StyleBoxFlat.new()
	tile.bg_color = UiTheme.CREAM
	tile.set_corner_radius_all(8)
	tile.shadow_color = Color(0, 0, 0, 0.30)
	tile.shadow_size = 5
	tile.shadow_offset = Vector2(0, 2)
	draw_style_box(tile, Rect2(Vector2.ZERO, size))
	UiTheme.draw_icon(self, kind, size * 0.5, 22.0, UiTheme.CHEM_COLORS.get(kind, Color.WHITE))
