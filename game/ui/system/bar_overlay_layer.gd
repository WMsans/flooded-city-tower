class_name BarOverlayLayer
extends Control
## Overlay canvas layer of Bar, authored as a child in bar.tscn.

var owner_bar: Control


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # icons shrink a lot


func _draw() -> void:
	if owner_bar != null and is_instance_valid(owner_bar):
		owner_bar._draw_overlay(self)
