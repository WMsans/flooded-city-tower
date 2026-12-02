class_name CreativeUI
extends CanvasLayer
## The debug creative mode's own UI: the city's materials as a clickable palette, a crosshair and a readout.
## Materials live in the palette while the mouse is free (Esc); the readout shows the pick while flying.

signal material_chosen(id: int)

var _group := ButtonGroup.new()
var _on := false

@onready var _palette: PanelContainer = $Palette
@onready var _grid: GridContainer = $Palette/Margin/VBox/Grid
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


func button_count() -> int:
	return _grid.get_child_count()


func set_on(on: bool) -> void:
	_on = on
	visible = on
	set_process(on)
	if on:
		_process(0.0)


func set_readout(material_name: String, brush: float) -> void:
	_readout.text = "CREATIVE · %s · brush %.1f m\nEsc: mouse · LMB dig · RMB place · wheel: brush · F1: off" \
			% [material_name, brush]


func _process(_dt: float) -> void:
	_palette.visible = _on and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


## A material's colour as a small square, for the palette buttons.
static func swatch(c: Color) -> ImageTexture:
	var img := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)
