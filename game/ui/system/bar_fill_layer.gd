class_name BarFillLayer
extends Control
## Fill canvas layer of Bar, authored as a child in bar.tscn.

var owner_bar: Control


func _draw() -> void:
	if owner_bar != null and is_instance_valid(owner_bar):
		owner_bar._draw_fill(self)
