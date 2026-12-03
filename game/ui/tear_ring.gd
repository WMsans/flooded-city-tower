class_name TearRing
extends Control
## Radial progress ring around the crosshair while holding to tear terrain or cut a fragment.

const RADIUS := 14.0
const WIDTH := 3.0

var progress := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_progress(p: float) -> void:
	var clamped := clampf(p, 0.0, 1.0)
	if is_equal_approx(clamped, progress) and visible == (clamped > 0.0):
		return
	progress = clamped
	visible = progress > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	if progress <= 0.0:
		return
	var center := size * 0.5
	draw_arc(center, RADIUS, 0.0, TAU, 32, Color(0.06, 0.09, 0.12, 0.55), WIDTH, true)
	draw_arc(center, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * progress, 32, Color(0.98, 0.99, 1.0, 0.95), WIDTH, true)
