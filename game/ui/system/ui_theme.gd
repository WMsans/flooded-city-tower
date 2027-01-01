class_name UiTheme
## PEAK Field-Guide palette, cached Theme, StyleBoxFlat builders, curated material swatches and
## procedural vector icons. Self-contained: no autoload, no external addons.

const PAPER := Color("#e3dbd1")
const PAPER_DARK := Color("#c4c2ba")
const CREAM := Color("#dedbc2")
const TEAL := Color("#1a444d")
const TEAL_LIGHT := Color("#2c6470")
const BROWN := Color("#574d3d")
const LIME := Color("#59c700")
const LIME_ACCENT := Color("#bded1c")
const ORANGE := Color("#ff5400")
const CYAN := Color("#00bdff")
const RED_HOT := Color("#c90a17")
const RED_DEEP := Color("#910202")
const GOLD := Color("#ffbd14")
const SHADOW := Color(0, 0, 0, 0.30)

const INK := TEAL
const TRACK := TEAL
const PANEL := PAPER
const TEXT := CREAM
const TEXT_MUTED := Color("#dedbc2", 0.65)
const TEXT_ON_PAPER := BROWN
const TEXT_MUTED_ON_PAPER := Color("#574d3d", 0.65)
const ACCENT := LIME_ACCENT
const HEALTH_OK_TOP := LIME
const HEALTH_OK_BOT := LIME
const HEALTH_LOW_TOP := Color("#ff3b30")
const HEALTH_LOW_BOT := RED_HOT
const INJURY_A := Color("#e03642")
const INJURY_B := INJURY_A
const FROST_TOP := CYAN
const FROST_BOT := CYAN
const SCORCH_TOP := Color("#ff9a1f")
const SCORCH_BOT := SCORCH_TOP
const BURN := ORANGE
const FLOOD := Color("#1f4fd8")
const SHOCK := Color("#ffe03a")
const POISON := Color("#9b4fd0")
const BRUISE := Color("#7d7591")

const CHEM_COLORS := {
	&"fire": Color("#ff5400"),
	&"wet": Color("#00a6e8"),
	&"oil": Color("#6e622d"),
	&"frost": Color("#00bdff"),
	&"charge": Color("#ffbd14"),
}

const FONT_PATH := "res://game/ui/fonts/DarumadropOne-Regular.ttf"

## Curated readable swatch for every Mat id (0..24).
const MAT_COLORS := Mat.COLORS

const _ICON_KINDS: Array[StringName] = [
	&"injury", &"frost", &"scorch", &"fire", &"wet", &"oil", &"charge",
	&"flood", &"poison", &"bruise",
]

static var _shared: Theme = null
static var _font: Font = null


static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH)
	return _font


static func theme() -> Theme:
	if _shared == null:
		_shared = _build()
	return _shared


static func _build() -> Theme:
	var out := Theme.new()
	out.default_font = font()
	out.default_font_size = 18
	out.set_color(&"font_color", &"Label", TEXT)
	out.set_stylebox(&"panel", &"PanelContainer", panel())
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		out.set_color(c, &"Button", TEXT)
	out.set_color(&"font_disabled_color", &"Button", Color(TEXT, 0.4))
	out.set_stylebox(&"normal", &"Button", _button_normal())
	out.set_stylebox(&"hover", &"Button", _button_hover())
	out.set_stylebox(&"pressed", &"Button", _button_pressed())
	out.set_stylebox(&"disabled", &"Button", _button_disabled())
	out.set_stylebox(&"focus", &"Button", _button_focus())
	return out


static func panel(_rim: Color = INK) -> StyleBoxFlat:
	return _with_shadow(_box(PAPER, 12, 26.0, 22.0), 0.35, 12, Vector2(0, 8))


static func chip(_rim: Color = INK) -> StyleBoxFlat:
	return _with_shadow(_box(CREAM, 8, 10.0, 5.0), 0.30, 6, Vector2(0, 3))


static func toast(rim: Color) -> StyleBoxFlat:
	var box := _with_shadow(_box(PAPER, 10, 14.0, 10.0), 0.30, 8, Vector2(0, 4))
	box.border_color = rim
	box.border_width_top = 6
	return box


static func keycap() -> StyleBoxFlat:
	var box := _with_shadow(_box(CREAM, 8, 9.0, 3.0), 0.30, 6, Vector2(0, 3))
	box.border_color = PAPER_DARK
	box.border_width_bottom = 3
	return box


static func _button_normal() -> StyleBoxFlat:
	return _with_shadow(_box(TEAL, 10, 18.0, 10.0), 0.27, 6, Vector2(0, 4))


static func _button_hover() -> StyleBoxFlat:
	var box := _with_shadow(_box(TEAL_LIGHT, 10, 18.0, 10.0), 0.27, 6, Vector2(0, 4))
	_with_border(box, LIME_ACCENT, 3)
	return box


static func _button_pressed() -> StyleBoxFlat:
	# Same total height as normal, nudged 2 px down so the label reads as pressed in.
	var box := _with_shadow(_box(Color("#12343b"), 10, 18.0, 10.0), 0.27, 6, Vector2(0, 4))
	_with_border(box, LIME_ACCENT, 3)
	box.content_margin_top = 12.0
	box.content_margin_bottom = 8.0
	return box


static func _button_focus() -> StyleBoxFlat:
	var box := _box(Color(0, 0, 0, 0), 10, 18.0, 10.0)
	_with_border(box, LIME_ACCENT, 3)
	return box


static func _button_disabled() -> StyleBoxFlat:
	return _box(Color(TEAL, 0.5), 10, 18.0, 10.0)


static func _box(fill: Color, radius: int, pad_h: float, pad_v: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad_h
	box.content_margin_right = pad_h
	box.content_margin_top = pad_v
	box.content_margin_bottom = pad_v
	return box


static func _with_shadow(box: StyleBoxFlat, alpha: float, size: int, offset: Vector2) -> StyleBoxFlat:
	box.shadow_color = Color(0, 0, 0, alpha)
	box.shadow_size = size
	box.shadow_offset = offset
	return box


static func _with_border(box: StyleBoxFlat, color: Color, width: int) -> StyleBoxFlat:
	box.border_color = color
	box.set_border_width_all(width)
	return box


static func material_color(mat_id: int, fallback: VoxelMaterialDef = null) -> Color:
	return Mat.color(mat_id, fallback, TEXT_MUTED)


## Draws a crisp procedural vector glyph centred at `center` with diameter `size`, from within a
## CanvasItem's _draw(). A subtle ink offset under the glyph keeps it legible on any fill.
static func draw_icon(canvas: CanvasItem, kind: StringName, center: Vector2, size: float, color := Color.WHITE) -> void:
	if not _ICON_KINDS.has(kind) or size <= 0.0:
		return
	_draw_glyph(canvas, kind, center + Vector2(0.0, maxf(1.0, size * 0.08)), size, Color(0, 0, 0, 0.45))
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
		&"scorch":
			# A sun: disc and eight rays.
			canvas.draw_circle(center, h * 0.42, color)
			for i in 8:
				var ray := Vector2.from_angle(TAU * float(i) / 8.0)
				canvas.draw_line(center + ray * h * 0.60, center + ray * h * 0.95, color, width, true)
		&"flood":
			# Two stacked waves.
			for y: float in [-0.32, 0.32]:
				var wave := PackedVector2Array()
				for i in 13:
					var x := lerpf(-0.9, 0.9, float(i) / 12.0)
					wave.append(center + Vector2(x, y + 0.22 * sin(x / 0.9 * TAU)) * h)
				canvas.draw_polyline(wave, color, width, true)
		&"poison":
			# Three bubbles.
			canvas.draw_circle(center + Vector2(-0.25, 0.35) * h, h * 0.48, color)
			canvas.draw_circle(center + Vector2(0.48, -0.12) * h, h * 0.32, color)
			canvas.draw_circle(center + Vector2(-0.12, -0.62) * h, h * 0.22, color)
		&"bruise":
			# A four-point impact star.
			var star := PackedVector2Array()
			for i in 8:
				star.append(center + Vector2.from_angle(TAU * float(i) / 8.0) * h * (0.95 if i % 2 == 0 else 0.34))
			canvas.draw_colored_polygon(star, color)
		&"fire":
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
