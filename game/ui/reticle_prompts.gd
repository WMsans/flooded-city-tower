class_name ReticlePrompts
extends VBoxContainer
## Nintendo-style reticle-adjacent prompt stack: strictly at most 2 pooled rounded pills,
## each with a crisp keycap badge (or custom-drawn LMB/RMB/MMB mouse glyph) and action label.

const MAX_PILLS := 2
const OFFSET_EMPTY := 20.0
const OFFSET_HOLDING := 30.0

var _pill_default: StyleBoxFlat
var _pill_accent: StyleBoxFlat
var _keycap_style: StyleBoxFlat
var _pills: Array[PanelContainer] = []


class MouseGlyph extends Control:
	var button: StringName = &"RMB"
	var _body: StyleBoxFlat
	var _lmb: StyleBoxFlat
	var _rmb: StyleBoxFlat
	var _mmb: StyleBoxFlat

	func _init() -> void:
		custom_minimum_size = Vector2(16, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body = StyleBoxFlat.new()
		_body.bg_color = Color(0.17, 0.23, 0.28, 1.0)
		_body.border_color = Color(0.89, 0.93, 0.95, 1.0)
		_body.set_border_width_all(1)
		_body.set_corner_radius_all(6)
		_lmb = StyleBoxFlat.new()
		_lmb.bg_color = Color(0.96, 0.98, 0.99, 1.0)
		_lmb.corner_radius_top_left = 5
		_rmb = StyleBoxFlat.new()
		_rmb.bg_color = Color(0.96, 0.98, 0.99, 1.0)
		_rmb.corner_radius_top_right = 5
		_mmb = StyleBoxFlat.new()
		_mmb.bg_color = Color(0.96, 0.98, 0.99, 1.0)
		_mmb.set_corner_radius_all(2)

	func set_button(b: StringName) -> void:
		if button == b:
			return
		button = b
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_body, Rect2(Vector2(1.5, 1.5), Vector2(13.0, 17.0)))
		if button == &"LMB":
			draw_style_box(_lmb, Rect2(Vector2(2.5, 2.5), Vector2(5.5, 6.5)))
		elif button == &"RMB":
			draw_style_box(_rmb, Rect2(Vector2(8.0, 2.5), Vector2(5.5, 6.5)))
		draw_line(Vector2(8.0, 2.0), Vector2(8.0, 9.0), Color(0.17, 0.23, 0.28, 1.0), 1.2)
		draw_line(Vector2(2.0, 9.0), Vector2(14.0, 9.0), Color(0.89, 0.93, 0.95, 0.6), 1.0)
		if button == &"MMB":
			draw_style_box(_mmb, Rect2(Vector2(6.5, 3.0), Vector2(3.0, 5.0)))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 5)
	_build_styles()
	for i in MAX_PILLS:
		var pill := _make_pill(i == 1)
		add_child(pill)
		_pills.append(pill)


func _build_styles() -> void:
	_pill_default = StyleBoxFlat.new()
	_pill_default.bg_color = Color(0.06, 0.09, 0.12, 0.82)
	_pill_default.border_color = Color(1.0, 1.0, 1.0, 0.24)
	_pill_default.set_border_width_all(1)
	_pill_default.set_corner_radius_all(14)
	_pill_default.content_margin_left = 5
	_pill_default.content_margin_right = 11
	_pill_default.content_margin_top = 4
	_pill_default.content_margin_bottom = 4
	_pill_default.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_pill_default.shadow_size = 4
	_pill_default.shadow_offset = Vector2(0, 2)

	_pill_accent = _pill_default.duplicate() as StyleBoxFlat
	_pill_accent.bg_color = Color(0.08, 0.28, 0.19, 0.90)
	_pill_accent.border_color = Color(0.49, 0.95, 0.66, 1.0)
	_pill_accent.shadow_color = Color(0.40, 0.94, 0.61, 0.35)

	_keycap_style = StyleBoxFlat.new()
	_keycap_style.bg_color = Color(0.95, 0.97, 0.98, 1.0)
	_keycap_style.border_color = Color(0.48, 0.55, 0.60, 1.0)
	_keycap_style.border_width_bottom = 2
	_keycap_style.set_corner_radius_all(5)
	_keycap_style.content_margin_left = 5
	_keycap_style.content_margin_right = 5
	_keycap_style.content_margin_top = 1
	_keycap_style.content_margin_bottom = 1


func _make_pill(secondary: bool) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.add_theme_stylebox_override(&"panel", _pill_default)
	pill.visible = false
	if secondary:
		pill.modulate.a = 0.85

	var row := HBoxContainer.new()
	row.name = &"Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill.add_child(row)

	var keycap := PanelContainer.new()
	keycap.name = &"Keycap"
	keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keycap.add_theme_stylebox_override(&"panel", _keycap_style)
	row.add_child(keycap)

	var key_label := Label.new()
	key_label.name = &"Key"
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.add_theme_color_override(&"font_color", Color(0.09, 0.13, 0.16, 1.0))
	key_label.add_theme_font_size_override(&"font_size", 12 if not secondary else 11)
	keycap.add_child(key_label)

	var mouse := MouseGlyph.new()
	mouse.name = &"Mouse"
	mouse.visible = false
	row.add_child(mouse)

	var text := Label.new()
	text.name = &"Text"
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_color_override(&"font_color", Color(0.96, 0.97, 0.98, 1.0))
	text.add_theme_font_size_override(&"font_size", 13 if not secondary else 12)
	row.add_child(text)

	return pill


func set_prompts(items: Array[Dictionary], holding := false) -> void:
	offset_left = OFFSET_HOLDING if holding else OFFSET_EMPTY
	var count := mini(items.size(), MAX_PILLS)
	for i in MAX_PILLS:
		var pill := _pills[i]
		if i >= count:
			pill.visible = false
			continue
		var item := items[i]
		var key_str: String = item.get("key", "")
		var label_str: String = item.get("label", "")
		var accent: StringName = item.get("accent", &"")
		pill.add_theme_stylebox_override(&"panel", _pill_accent if accent != &"" else _pill_default)
		var keycap: Control = pill.get_node(^"Row/Keycap")
		var mouse := pill.get_node(^"Row/Mouse") as MouseGlyph
		var is_mouse := key_str == "LMB" or key_str == "RMB" or key_str == "MMB"
		keycap.visible = not is_mouse
		mouse.visible = is_mouse
		if is_mouse:
			mouse.set_button(StringName(key_str))
		else:
			(pill.get_node(^"Row/Keycap/Key") as Label).text = key_str
		(pill.get_node(^"Row/Text") as Label).text = label_str
		pill.visible = true


func visible_pill_count() -> int:
	var n := 0
	for p in _pills:
		if p.visible:
			n += 1
	return n


func pill_labels() -> Array[String]:
	var out: Array[String] = []
	for p in _pills:
		if p.visible:
			out.append((p.get_node(^"Row/Text") as Label).text)
	return out
