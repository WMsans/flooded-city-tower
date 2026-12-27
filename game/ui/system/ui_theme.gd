class_name UiTheme
## Classic PEAK Tactile palette, cached Theme, StyleBoxFlat builders, curated material swatches and
## procedural vector icons. Self-contained: no autoload, no external addons.

const INK := Color("#111822")
const TRACK := Color("#17202b")
const PANEL := Color("#141d28", 0.90)
const TEXT := Color("#fff6e5")
const TEXT_MUTED := Color("#b8c7d9")
const ACCENT := Color("#ffd15c")
const HEALTH_OK_TOP := Color("#62ec8c")
const HEALTH_OK_BOT := Color("#2ec964")
const HEALTH_LOW_TOP := Color("#ff6b6b")
const HEALTH_LOW_BOT := Color("#d92626")
const INJURY_A := Color("#e63946")
const INJURY_B := Color("#c42836")
const FROST_TOP := Color("#7be8ff")
const FROST_BOT := Color("#37c5ef")
const SCORCH_TOP := Color("#ff9f38")
const SCORCH_BOT := Color("#eb5e1a")

const CHEM_COLORS := {
	&"fire": Color("#ff7a22"),
	&"wet": Color("#3797ff"),
	&"oil": Color("#6e622d"),
	&"frost": Color("#58d8ff"),
	&"charge": Color("#f5d226"),
}

## Curated readable swatch for every Mat id (0..24): textured materials like Rubble and Concrete
## have white color_a/color_b in city_materials.tres, so the bar cannot read their colors directly.
const MAT_COLORS := {
	Mat.RUBBLE: Color("#8c857b"),
	Mat.CONCRETE: Color("#9aa6b2"),
	Mat.TIMBER: Color("#b57642"),
	Mat.STEEL: Color("#6c8399"),
	Mat.ICE: Color("#9fe8ff"),
	Mat.FUEL: Color("#cf3a3a"),
	Mat.WATER: Color("#399ce8"),
	Mat.BROKEN_CONCRETE: Color("#79848f"),
	Mat.RUBBER: Color("#434954"),
	Mat.FOAM: Color("#ecd287"),
	Mat.CHAR: Color("#2c282a"),
	Mat.FOUNDATION: Color("#6b665e"),
	Mat.SLUDGE: Color("#5a6345"),
	Mat.PERMAFROST: Color("#7fa9bd"),
	Mat.BRICK: Color("#b85741"),
	Mat.OVERGROWTH: Color("#4fa359"),
	Mat.ROCK: Color("#7f7a70"),
	Mat.SAND: Color("#d9bc7a"),
	Mat.RUSTED_STEEL: Color("#9e5b40"),
	Mat.MOSS_STONE: Color("#6f7f68"),
	Mat.CLIFF_ROCK: Color("#7d756a"),
	Mat.FOLIAGE: Color("#3a7d44"),
	Mat.SNOW: Color("#eef7fc"),
	Mat.WEATHERED_STONE: Color("#a39b8b"),
	Mat.GLASS: Color("#bceef5"),
}

const RIM_WIDTH := 3
const SHADOW_COLOR := Color("#0a1018", 0.65)
const SHADOW_OFFSET := Vector2(0, 3)
const SHADOW_SIZE := 2

const _ICON_KINDS: Array[StringName] = [
	&"injury", &"frost", &"scorch", &"fire", &"wet", &"oil", &"charge",
]

static var _shared: Theme = null


static func theme() -> Theme:
	if _shared == null:
		_shared = _build()
	return _shared


static func _build() -> Theme:
	var out := Theme.new()
	out.default_font_size = 16
	out.set_color(&"font_color", &"Label", TEXT)
	out.set_stylebox(&"panel", &"PanelContainer", panel())
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		out.set_color(c, &"Button", TEXT)
	out.set_color(&"font_disabled_color", &"Button", Color(TEXT, 0.4))
	out.set_stylebox(&"normal", &"Button", _button_box(PANEL, INK))
	out.set_stylebox(&"hover", &"Button", _button_box(PANEL, ACCENT))
	out.set_stylebox(&"pressed", &"Button", _button_pressed())
	out.set_stylebox(&"disabled", &"Button", _button_box(PANEL, INK))
	out.set_stylebox(&"focus", &"Button", _button_box(Color(0, 0, 0, 0), ACCENT))
	return out


static func panel(rim := INK) -> StyleBoxFlat:
	return _box(PANEL, rim, 16, 20.0, 20.0)


static func chip(rim := INK) -> StyleBoxFlat:
	return _box(PANEL, rim, 14, 10.0, 5.0)


static func toast(rim: Color) -> StyleBoxFlat:
	return _box(PANEL, rim, 14, 14.0, 10.0)


static func _button_box(fill: Color, rim: Color) -> StyleBoxFlat:
	return _box(fill, rim, 12, 16.0, 10.0)


static func _button_pressed() -> StyleBoxFlat:
	# Same total height as normal, nudged 2 px down so the label reads as pressed in.
	var box := _box(INK, ACCENT, 12, 16.0, 10.0)
	box.content_margin_top = 12.0
	box.content_margin_bottom = 8.0
	return box


static func _box(fill: Color, rim: Color, radius: int, pad_h: float, pad_v: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = rim
	box.set_border_width_all(RIM_WIDTH)
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	box.shadow_color = SHADOW_COLOR
	box.shadow_offset = SHADOW_OFFSET
	box.shadow_size = SHADOW_SIZE
	return box


static func material_color(mat_id: int, fallback: VoxelMaterialDef = null) -> Color:
	if MAT_COLORS.has(mat_id):
		return MAT_COLORS[mat_id]
	if fallback != null:
		return fallback.color_a.lerp(fallback.color_b, 0.5)
	return TEXT_MUTED


## Draws a crisp procedural vector glyph centred at `center` with diameter `size`, from within a
## CanvasItem's _draw(). A subtle ink offset under the glyph keeps it legible on any fill.
static func draw_icon(canvas: CanvasItem, kind: StringName, center: Vector2, size: float, color := Color.WHITE) -> void:
	if not _ICON_KINDS.has(kind) or size <= 0.0:
		return
	_draw_glyph(canvas, kind, center + Vector2(0.0, maxf(1.0, size * 0.08)), size, Color(INK, 0.6))
	_draw_glyph(canvas, kind, center, size, color)


static func _draw_glyph(canvas: CanvasItem, kind: StringName, center: Vector2, size: float, color: Color) -> void:
	var h := size * 0.5
	var width := maxf(1.5, size * 0.14)
	match kind:
		&"injury":
			# A jagged heartbeat/crack line.
			var pulse := PackedVector2Array([
				center + Vector2(-0.9, 0.0) * h,
				center + Vector2(-0.45, 0.0) * h,
				center + Vector2(-0.22, -0.62) * h,
				center + Vector2(0.02, 0.62) * h,
				center + Vector2(0.28, -0.38) * h,
				center + Vector2(0.48, 0.0) * h,
				center + Vector2(0.9, 0.0) * h,
			])
			canvas.draw_polyline(pulse, color, width, true)
		&"frost":
			# Three diameters with small branch ticks read as a six-spoke snowflake.
			for i in 3:
				var a := TAU * float(i) / 3.0
				var dir := Vector2(cos(a), sin(a))
				canvas.draw_line(center - dir * h * 0.9, center + dir * h * 0.9, color, width, true)
				for s: float in [1.0, -1.0]:
					var tip := center + dir * h * 0.62 * s
					canvas.draw_line(tip, tip + dir.rotated(PI / 4.0) * h * 0.28, color, width * 0.8, true)
					canvas.draw_line(tip, tip + dir.rotated(-PI / 4.0) * h * 0.28, color, width * 0.8, true)
		&"scorch", &"fire":
			var flame := PackedVector2Array([
				center + Vector2(0.0, -0.95) * h,
				center + Vector2(0.32, -0.32) * h,
				center + Vector2(0.62, 0.20) * h,
				center + Vector2(0.50, 0.64) * h,
				center + Vector2(0.0, 0.95) * h,
				center + Vector2(-0.50, 0.64) * h,
				center + Vector2(-0.62, 0.20) * h,
				center + Vector2(-0.32, -0.25) * h,
				center + Vector2(-0.12, -0.55) * h,
			])
			canvas.draw_colored_polygon(flame, color)
		&"wet", &"oil":
			var drop := PackedVector2Array([
				center + Vector2(0.0, -0.95) * h,
				center + Vector2(0.26, -0.38) * h,
				center + Vector2(0.56, 0.12) * h,
				center + Vector2(0.58, 0.46) * h,
				center + Vector2(0.34, 0.82) * h,
				center + Vector2(0.0, 0.96) * h,
				center + Vector2(-0.34, 0.82) * h,
				center + Vector2(-0.58, 0.46) * h,
				center + Vector2(-0.56, 0.12) * h,
				center + Vector2(-0.26, -0.38) * h,
			])
			canvas.draw_colored_polygon(drop, color)
		&"charge":
			var bolt := PackedVector2Array([
				center + Vector2(0.35, -0.95) * h,
				center + Vector2(-0.45, 0.10) * h,
				center + Vector2(0.05, 0.10) * h,
				center + Vector2(-0.10, 0.95) * h,
				center + Vector2(0.45, -0.10) * h,
				center + Vector2(0.0, -0.10) * h,
			])
			canvas.draw_colored_polygon(bolt, color)
