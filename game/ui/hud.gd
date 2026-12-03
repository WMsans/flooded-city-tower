extends CanvasLayer
## The local player's few things on screen: the crosshair, the slots, and a hint when a glue is in reach.

@export var player: Player

@onready var _slots: HBoxContainer = $Slots
@onready var _hint: Label = $Hint


func _ready() -> void:
	player.backpack.changed.connect(_draw)
	_draw()


func _process(_dt: float) -> void:
	var hand := player.hand as GameHand
	_hint.visible = hand != null and hand.is_holding() and not hand.get_bond_candidate().is_empty()


func _draw() -> void:
	for c in _slots.get_children():
		c.queue_free()
	var pack := player.backpack
	for i in pack.slots.size():
		var l := Label.new()
		var s: Variant = pack.slots[i]
		l.text = "[ %s ]" % _name(s) if i == pack.active else "  %s  " % _name(s)
		l.add_theme_color_override(&"font_outline_color", Color.BLACK)
		l.add_theme_constant_override(&"outline_size", 4)
		_slots.add_child(l)


static func _name(s: Variant) -> String:
	if s == null:
		return "-"
	if s is Dictionary:
		return "piece"
	if s is Bucket:
		return "bucket (full)" if s.full else "bucket"
	return String(s.get_meta(&"device", s.name)).replace("_", " ")
