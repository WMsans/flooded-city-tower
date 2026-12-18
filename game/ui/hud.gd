extends CanvasLayer
## The local player's HUD: crosshair, reticle prompts, and what the tank holds: the total (a big number that rolls to its
## value), a bar of what it is made of, the material there is most of with a dot for each state it carries, the relics
## held, and a toast for each one picked up.

const SHOWS := 0.3 ## a state above this gets its dot
const HOT := 100.0 ## degrees C: the temperature's own mark
const ROLL := 12.0 ## how fast the number catches up (1 / s)
const TOAST := 3.0 ## seconds a pickup is announced
const DOTS := {
	&"temperature": "ff4030", &"fire_strength": "ff9a20", &"wetness": "3d8bff",
	&"oil": "8a7a30", &"frost": "a8ecff", &"charge": "ffe93d",
}

@export var player: Player

@onready var _prompts: ReticlePrompts = $ReticlePrompts
@onready var _readout: RichTextLabel = $Readout

var _materials := Mat.set_().materials
var _number := Label.new()
var _bar := HBoxContainer.new()
var _relics := HBoxContainer.new()
var _toasts := VBoxContainer.new()
var _shown := 0.0 ## the number on screen, on its way to the tank's total
var _stacks := {} ## relic id -> stacks, as last drawn


func _ready() -> void:
	_prompts.set_prompts([], false)
	_number.name = "TankNumber"
	_number.add_theme_font_size_override(&"font_size", 40)
	_number.add_theme_constant_override(&"outline_size", 6)
	_number.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_number.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_number.position = Vector2(16, -200)
	_bar.name = "MixBar"
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bar.position = Vector2(16, -146)
	_bar.custom_minimum_size = Vector2(300, 8)
	_bar.add_theme_constant_override(&"separation", 0)
	_relics.name = "RelicRow"
	_relics.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_relics.position = Vector2(16, 16)
	_relics.add_theme_constant_override(&"separation", 14)
	_toasts.name = "Toasts"
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.position = Vector2(-150, 60)
	for n: Control in [_number, _bar, _relics, _toasts]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(n)
	player.sprayer.changed.connect(_draw_bar)
	player.sprayer.relics.changed.connect(_draw_relics)
	for r: Relic in player.sprayer.relics.items: # already held: drawn, not announced
		_stacks[r.id()] = r.stacks
	_draw_bar()
	_draw_relics()


## One segment per material held, as wide as its share of the tank.
func _draw_bar() -> void:
	for c in _bar.get_children():
		c.queue_free()
		_bar.remove_child(c)
	var tank := player.sprayer.tank
	for m: int in tank.held:
		var seg := ColorRect.new()
		var d: VoxelMaterialDef = _materials[m]
		seg.color = d.color_a.lerp(d.color_b, 0.5)
		seg.custom_minimum_size = Vector2(0, 8)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.size_flags_stretch_ratio = maxf(float(tank.amount_of(m)), 0.001)
		_bar.add_child(seg)


func _draw_relics() -> void:
	for c in _relics.get_children():
		c.queue_free()
		_relics.remove_child(c)
	var now := {}
	for r: Relic in player.sprayer.relics.items:
		var l := Label.new()
		l.text = r.title() if r.stacks == 1 else "%s \u00d7%d" % [r.title(), r.stacks]
		l.add_theme_color_override(&"font_color", r.color())
		l.add_theme_color_override(&"font_outline_color", Color.BLACK)
		l.add_theme_constant_override(&"outline_size", 4)
		_relics.add_child(l)
		now[r.id()] = r.stacks
		if r.stacks > int(_stacks.get(r.id(), 0)):
			_toast(r)
	_stacks = now


func _toast(r: Relic) -> void:
	var l := Label.new()
	l.text = "%s\n%s" % [r.title(), r.blurb()]
	l.add_theme_color_override(&"font_color", r.color())
	l.add_theme_color_override(&"font_outline_color", Color.BLACK)
	l.add_theme_constant_override(&"outline_size", 4)
	_toasts.add_child(l)
	get_tree().create_timer(TOAST).timeout.connect(l.queue_free)


func _process(dt: float) -> void:
	var tank := player.sprayer.tank
	var goal := float(tank.total())
	_shown = goal if absf(goal - _shown) < 0.5 else lerpf(_shown, goal, 1.0 - exp(-ROLL * dt))
	_number.text = Num.short(roundi(_shown))
	var text := "-"
	if not tank.empty():
		var m := tank.dominant()
		var state := tank.state_of(m)
		text = _materials[m].resource_name
		for f: StringName in DOTS:
			if float(state.get(f, 0.0)) > (HOT if f == &"temperature" else SHOWS):
				text += " [color=#%s]\u2022[/color]" % DOTS[f]
	if text != _readout.text:
		_readout.text = text
