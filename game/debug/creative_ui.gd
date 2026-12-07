class_name CreativeUI
extends CanvasLayer
## The debug creative mode's own UI: the city's materials and the things it can spawn as a clickable palette, a
## crosshair and a readout. The palette lives on screen while the mouse is free (Esc); the readout shows the pick
## while flying.

signal material_chosen(id: int)
signal item_chosen(name: StringName)

var _group := ButtonGroup.new() ## shared by both lists: what RMB does is one pick
var _on := false

@onready var _palette: PanelContainer = $Palette
@onready var _grid: GridContainer = $Palette/Margin/Scroll/VBox/Grid
@onready var _items: GridContainer = $Palette/Margin/Scroll/VBox/Items
@onready var _readout: Label = $Readout


func _ready() -> void:
	set_on(false)


## One toggle button per material, in material id order, `selected` pressed.
func build(mats: Array, selected: int) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for i in mats.size():
		var id := i
		var b := Button.new()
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


## One toggle button per spawnable item, in the same group as the materials, so picking one unpicks the other.
func build_items(names: Array, selected: StringName = &"") -> void:
	for c in _items.get_children():
		_items.remove_child(c)
		c.queue_free()
	for n: StringName in names:
		var b := Button.new()
		b.text = String(n).replace("_", " ").capitalize()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				item_chosen.emit(n))
		_items.add_child(b)
		if n == selected:
			b.button_pressed = true


func button_count() -> int:
	return _grid.get_child_count()


func item_count() -> int:
	return _items.get_child_count()


func set_on(on: bool) -> void:
	_on = on
	visible = on
	set_process(on)
	if on:
		_process(0.0)


func set_readout(pick: String, brush: float, time_label := "") -> void:
	var head := "CREATIVE · %s · brush %.1f m" % [pick, brush]
	var tail := "Esc: mouse · LMB dig · RMB place/spawn · wheel: brush · F1: off"
	if time_label != "":
		head += " · %s" % time_label
		tail += " · [/]: time"
	_readout.text = "%s\n%s" % [head, tail]


func _process(_dt: float) -> void:
	_palette.visible = _on and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


## A material's colour as a small square, for the palette buttons.
static func swatch(c: Color) -> ImageTexture:
	var img := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)
