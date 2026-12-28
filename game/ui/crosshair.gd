class_name Crosshair
extends Control
## PEAK cream dot crosshair with a soft offset shadow.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c + Vector2(0.0, 1.5), 5.5, Color(0, 0, 0, 0.35))
	draw_circle(c, 5.0, UiTheme.CREAM)
