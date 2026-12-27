class_name Bar
extends Control
## Reusable Classic PEAK Tactile capsule bar: left/right compounding segments, spring chase,
## diagonal stripes, capacity ticks, embedded icons and flash pulses, with zero per-update child churn.

const SHADOW_COLOR := Color(0.04, 0.06, 0.09, 0.65)
const SHADOW_OFFSET := Vector2(0.0, 3.0)
const SPRING_STIFFNESS := 520.0
const SPRING_DAMPING := 42.0


class _FillLayer extends Control:
	var owner_bar: Control

	func _draw() -> void:
		if owner_bar != null and is_instance_valid(owner_bar):
			owner_bar._draw_fill(self)


class _OverlayLayer extends Control:
	var owner_bar: Control

	func _draw() -> void:
		if owner_bar != null and is_instance_valid(owner_bar):
			owner_bar._draw_overlay(self)


@export var bar_height: float = 28.0:
	set(value):
		bar_height = maxf(0.0, value)
		if _fill_layer != null:
			custom_minimum_size.y = bar_height
			_refresh()

@export var corner_radius: float = -1.0:
	set(value):
		corner_radius = value
		_refresh()

@export var outline_width: float = 3.0:
	set(value):
		outline_width = maxf(0.0, value)
		_refresh()

@export var divider_width: float = 2.0:
	set(value):
		divider_width = maxf(0.0, value)
		_refresh()

@export var tick_count: int = 0:
	set(value):
		tick_count = maxi(0, value)
		_refresh()

var _fill_layer: Control = null
var _overlay_layer: Control = null
var _fill_material: ShaderMaterial = null
var _shadow_box: StyleBoxFlat = null
var _outline_box: StyleBoxFlat = null

var _segments: Array[Dictionary] = []
var _targets: Dictionary = {}
var _springs: Dictionary = {}

var _flash_color := Color.WHITE
var _flash_duration := 0.0
var _flash_alpha := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0.0, bar_height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_box = StyleBoxFlat.new()
	_outline_box = StyleBoxFlat.new()

	_fill_layer = _FillLayer.new()
	_fill_layer.name = "FillLayer"
	_fill_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_layer.owner_bar = self
	_fill_material = ShaderMaterial.new()
	_fill_material.shader = preload("res://game/ui/system/bar_clip.gdshader")
	_fill_layer.material = _fill_material
	add_child(_fill_layer)
	_fill_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_overlay_layer = _OverlayLayer.new()
	_overlay_layer.name = "OverlayLayer"
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.owner_bar = self
	add_child(_overlay_layer)
	_overlay_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	resized.connect(_on_resized)


func _ready() -> void:
	_refresh()


func _process(delta: float) -> void:
	if not UiTransitions.is_enabled(self):
		var snapped := false
		if _flash_alpha != 0.0:
			_flash_alpha = 0.0
			snapped = true
		for id in _springs.keys():
			var spring: UiSpring = _springs[id]
			if spring.value != spring.rest or spring.velocity != 0.0:
				spring.value = spring.rest
				spring.velocity = 0.0
				snapped = true
			if not _targets.has(id) and is_zero_approx(spring.value):
				_springs.erase(id)
		if snapped:
			_sync_material()
			_redraw_layers()
		return

	var changed := false
	for id in _springs.keys():
		var spring: UiSpring = _springs[id]
		var before := spring.value
		spring.step(delta)
		if not is_equal_approx(before, spring.value):
			changed = true
		if not _targets.has(id) and absf(spring.value) < 0.005 and absf(spring.velocity) < 0.02:
			_springs.erase(id)
			changed = true
	if _flash_alpha > 0.0:
		var duration := maxf(_flash_duration, 0.001)
		_flash_alpha = maxf(0.0, _flash_alpha - delta / duration)
		changed = true
	if changed:
		_sync_material()
		_redraw_layers()


func set_segments(segments: Array[Dictionary]) -> void:
	var enabled := UiTransitions.is_enabled(self)
	var next_segments: Array[Dictionary] = []
	var next_targets: Dictionary = {}
	for raw in segments:
		var id := StringName(raw.get("id", &""))
		var fraction := clampf(float(raw.get("fraction", 0.0)), 0.0, 1.0)
		var top: Color = raw.get("color", UiTheme.TEXT_MUTED)
		var bottom: Color = raw.get("color_bottom", top)
		next_segments.append({
			"id": id,
			"fraction": fraction,
			"color": top,
			"color_bottom": bottom,
			"side": StringName(raw.get("side", &"left")),
			"striped": bool(raw.get("striped", false)),
			"icon": StringName(raw.get("icon", &"")),
			"icon_color": raw.get("icon_color", Color.WHITE),
		})
		next_targets[id] = fraction
		if _springs.has(id):
			var spring: UiSpring = _springs[id]
			spring.rest = fraction
			if not enabled:
				spring.value = fraction
				spring.velocity = 0.0
		else:
			var spring := UiSpring.new(fraction)
			spring.stiffness = SPRING_STIFFNESS
			spring.damping = SPRING_DAMPING
			if not enabled:
				spring.value = fraction
				spring.velocity = 0.0
			_springs[id] = spring
	_segments = next_segments
	_targets = next_targets
	for id in _springs.keys():
		if not next_targets.has(id):
			var spring: UiSpring = _springs[id]
			if not enabled:
				_springs.erase(id)
			else:
				spring.rest = 0.0
	_refresh()


func get_segment_fraction(id: StringName) -> float:
	if not _springs.has(id):
		return 0.0
	var spring: UiSpring = _springs[id]
	return clampf(spring.value, 0.0, 1.0)


func get_target_fraction(id: StringName) -> float:
	if not _targets.has(id):
		return 0.0
	return clampf(float(_targets[id]), 0.0, 1.0)


func get_segment_rect(id: StringName) -> Rect2:
	var layout := _compute_layout()
	var rect: Rect2 = layout.get(id, Rect2())
	return rect


func flash(color: Color, duration: float) -> void:
	_flash_color = color
	_flash_duration = maxf(0.0, duration)
	_flash_alpha = 1.0 if duration > 0.0 else 0.0
	_sync_material()
	_redraw_layers()


func _on_resized() -> void:
	_refresh()


func _refresh() -> void:
	if _fill_layer == null:
		return
	_sync_style()
	_sync_material()
	_redraw_layers()
	queue_redraw()


func _sync_style() -> void:
	var radius := maxi(0, int(round(_effective_radius())))
	if _shadow_box == null:
		_shadow_box = StyleBoxFlat.new()
	_shadow_box.bg_color = SHADOW_COLOR
	_shadow_box.draw_center = true
	_shadow_box.set_border_width_all(0)
	_shadow_box.set_corner_radius_all(radius)
	if _outline_box == null:
		_outline_box = StyleBoxFlat.new()
	_outline_box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_outline_box.draw_center = false
	_outline_box.border_color = UiTheme.INK
	_outline_box.set_border_width_all(maxi(0, int(round(outline_width))))
	_outline_box.set_corner_radius_all(radius)


func _sync_material() -> void:
	if _fill_material == null:
		return
	_fill_material.set_shader_parameter("rect_size", size)
	_fill_material.set_shader_parameter("corner_radius", _effective_radius())
	_fill_material.set_shader_parameter("flash_color", _flash_color)
	_fill_material.set_shader_parameter("flash_alpha", _flash_alpha)


func _effective_radius() -> float:
	if corner_radius < 0.0:
		return maxf(0.0, size.y * 0.5)
	return clampf(corner_radius, 0.0, minf(size.x, size.y) * 0.5)


func _redraw_layers() -> void:
	if _fill_layer != null:
		_fill_layer.queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func _draw() -> void:
	if _shadow_box != null:
		draw_style_box(_shadow_box, Rect2(SHADOW_OFFSET, size))


func _draw_fill(canvas: CanvasItem) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, size), UiTheme.TRACK)
	var rects := _compute_layout()
	for seg in _segments:
		var rect: Rect2 = rects.get(seg["id"], Rect2())
		if rect.size.x > 0.01:
			_draw_segment(canvas, rect, seg)
	if tick_count > 1:
		var tick_color := Color(UiTheme.TEXT, 0.22)
		for i in range(1, tick_count):
			var x := size.x * float(i) / float(tick_count)
			canvas.draw_line(Vector2(x, 0.0), Vector2(x, size.y), tick_color, 1.0, true)
	_draw_dividers(canvas, rects)


func _draw_segment(canvas: CanvasItem, rect: Rect2, seg: Dictionary) -> void:
	var top: Color = seg["color"]
	var bottom: Color = seg["color_bottom"]
	canvas.draw_polygon(
		PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]),
		PackedColorArray([top, top, bottom, bottom])
	)
	if bool(seg["striped"]):
		var stripe_color := Color(0.0, 0.0, 0.0, 0.22)
		var spacing := maxf(6.0, size.y * 0.32)
		var stripe_width := maxf(2.0, size.y * 0.10)
		var c := rect.position.x - rect.end.y
		var c_end := rect.end.x - rect.position.y
		while c <= c_end:
			var y0 := maxf(rect.position.y, rect.position.x - c)
			var y1 := minf(rect.end.y, rect.end.x - c)
			if y1 > y0:
				canvas.draw_line(Vector2(y0 + c, y0), Vector2(y1 + c, y1), stripe_color, stripe_width, true)
			c += spacing


func _draw_dividers(canvas: CanvasItem, rects: Dictionary) -> void:
	var visible: Array[Dictionary] = []
	for seg in _segments:
		var rect: Rect2 = rects.get(seg["id"], Rect2())
		if rect.size.x > 0.01:
			visible.append({"x": rect.position.x, "end": rect.end.x})
	visible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"]))
	for i in range(1, visible.size()):
		var prev_end := float(visible[i - 1]["end"])
		var next_start := float(visible[i]["x"])
		if absf(prev_end - next_start) <= 0.75:
			canvas.draw_rect(
				Rect2(next_start - divider_width * 0.5, 0.0, divider_width, size.y),
				UiTheme.INK
			)


func _draw_overlay(canvas: CanvasItem) -> void:
	if _outline_box != null:
		canvas.draw_style_box(_outline_box, Rect2(Vector2.ZERO, size))
	var rects := _compute_layout()
	var min_icon_width := size.y * 0.95
	for seg in _segments:
		var icon: StringName = seg["icon"]
		if icon == &"":
			continue
		var rect: Rect2 = rects.get(seg["id"], Rect2())
		if rect.size.x < min_icon_width or rect.size.x <= 0.0:
			continue
		var center := rect.position + rect.size * 0.5
		var icon_size := maxf(6.0, size.y * 0.58)
		UiTheme.draw_icon(canvas, icon, center, icon_size, seg["icon_color"])


func _compute_layout() -> Dictionary:
	var out: Dictionary = {}
	if size.x <= 0.0 or size.y <= 0.0:
		return out
	var inner_w := size.x
	var left_items: Array[Dictionary] = []
	var right_items: Array[Dictionary] = []
	for seg in _segments:
		if seg["side"] == &"right":
			right_items.append(seg)
		else:
			left_items.append(seg)

	var right_used := 0.0
	for seg in right_items:
		var fraction := get_segment_fraction(seg["id"])
		var available := maxf(0.0, inner_w - right_used)
		var width := minf(fraction * inner_w, available)
		var x := inner_w - right_used - width
		out[seg["id"]] = Rect2(x, 0.0, width, size.y)
		right_used += width

	var left_available := maxf(0.0, inner_w - right_used)
	var left_used := 0.0
	for seg in left_items:
		var fraction := get_segment_fraction(seg["id"])
		var available := maxf(0.0, left_available - left_used)
		var width := minf(fraction * inner_w, available)
		out[seg["id"]] = Rect2(left_used, 0.0, width, size.y)
		left_used += width

	return out
