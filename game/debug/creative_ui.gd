class_name CreativeUI
extends CanvasLayer
## The debug creative mode's own UI: the city's materials and the sandbox's rows of buttons as a clickable palette,
## a crosshair and a readout. The palette lives on screen while the mouse is free (Esc); the readout shows the pick
## while flying.

signal material_chosen(id: int)

const PALETTE_BUTTON_SCENE := preload("res://game/debug/palette_button.tscn")

var _group := ButtonGroup.new() ## one material is the pick
var _on := false

@onready var _palette: PanelContainer = $Palette
@onready var _title: Label = $Palette/Margin/Scroll/VBox/Title
@onready var _grid: GridContainer = $Palette/Margin/Scroll/VBox/Grid
@onready var _rows: VBoxContainer = $Palette/Margin/Scroll/VBox/Rows
@onready var _readout: Label = $Readout
@onready var _fps: Label = $Fps


func _ready() -> void:
	_palette.theme = UiTheme.theme()
	_palette.add_theme_stylebox_override(&"panel", UiTheme.panel())
	_title.add_theme_color_override(&"font_color", UiTheme.BROWN)
	_title.add_theme_font_size_override(&"font_size", 18)
	_readout.theme = UiTheme.theme()
	_readout.add_theme_color_override(&"font_color", UiTheme.CREAM)
	_readout.add_theme_font_size_override(&"font_size", 16)
	_readout.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	_readout.add_theme_constant_override(&"shadow_offset_x", 0)
	_readout.add_theme_constant_override(&"shadow_offset_y", 2)
	_fps.theme = UiTheme.theme()
	_fps.add_theme_color_override(&"font_color", UiTheme.CREAM)
	_fps.add_theme_font_size_override(&"font_size", 16)
	_fps.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	_fps.add_theme_constant_override(&"shadow_offset_x", 0)
	_fps.add_theme_constant_override(&"shadow_offset_y", 2)
	set_on(false)


## One toggle button per material, in material id order, `selected` pressed.
func build(mats: Array, selected: int) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for i in mats.size():
		var id := i
		var b: Button = PALETTE_BUTTON_SCENE.instantiate()
		b.text = str(mats[i].name)
		b.icon = swatch(mats[i].color_a)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				material_chosen.emit(id))
		_grid.add_child(b)
		if id == selected:
			b.button_pressed = true


## A titled row of buttons, one a name; `picked(name, pressed)` on each press. Toggles stay down.
func add_row(title: String, names: Array, toggle: bool, picked: Callable) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_color_override(&"font_color", UiTheme.BROWN)
	label.add_theme_font_size_override(&"font_size", 14)
	_rows.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 2
	_rows.add_child(grid)
	for n: String in names:
		var b: Button = PALETTE_BUTTON_SCENE.instantiate()
		b.text = n
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = toggle
		b.focus_mode = Control.FOCUS_NONE
		if toggle:
			b.toggled.connect(func(pressed: bool) -> void: picked.call(n, pressed))
		else:
			b.pressed.connect(func() -> void: picked.call(n, true))
		grid.add_child(b)


func button_count() -> int:
	return _grid.get_child_count()


func set_on(on: bool) -> void:
	_on = on
	visible = on
	set_process(on)
	if on:
		_process(0.0)


func set_readout(pick: String, brush: float, time_label := "") -> void:
	var head := "CREATIVE · %s · brush %.1f m" % [pick, brush]
	var tail := "Esc: mouse · LMB dig · RMB place · wheel: brush · click relic: remove · F1: off"
	if time_label != "":
		head += " · %s" % time_label
		tail += " · [/]: time"
	_readout.text = "%s\n%s" % [head, tail]


func _process(_dt: float) -> void:
	_palette.visible = _on and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	_fps.text = "%d FPS" % Engine.get_frames_per_second()


## A material's colour as a small square, for the palette buttons.
static func swatch(c: Color) -> ImageTexture:
	var img := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)
