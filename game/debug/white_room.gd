extends Node3D
## Standalone white test room: superflat floor, two walls, a pond, and every relic on reusable pedestals.

const PEDESTAL_SCRIPT := preload("res://game/debug/relic_pedestal.gd")
const TIER_ROWS := {&"common": -34.0, &"uncommon": -30.0, &"rare": -26.0, &"chaotic": -22.0}
const STARTER_ROW := -38.0
const ROW_SPACING := 2.4
const PEDESTAL_Y := 0.4
const SPAWN := Vector3(0, 0.5, 0)
const LOOK_AT := Vector3(0, 1.4, -30)

@onready var city: CityWorld = $City
@onready var player: Player = $Player


func _ready() -> void:
	_style_room()
	player.city = city
	player.position = SPAWN
	city.ready_to_play.connect(_start)
	_place_pedestals()
	_add_hud()
	_add_help()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"restart"):
		get_tree().reload_current_scene()


func _start() -> void:
	player.look_at_point(LOOK_AT)
	player.active = true


func _style_room() -> void:
	var env := city.environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.80, 0.83)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.75
	env.fog_enabled = false
	env.glow_enabled = false
	city.sun.light_color = Color.WHITE
	city.sun.light_energy = 0.95


func _place_pedestals() -> void:
	var ids := Relics.ids()
	var starter: Array[StringName] = []
	var by_tier := {&"common": [], &"uncommon": [], &"rare": [], &"chaotic": []}
	for id: StringName in ids:
		if id == &"bloody_burn":
			starter.append(id)
		else:
			by_tier[Relics.make(id).tier()].append(id)
	_place_row(starter, STARTER_ROW)
	for tier: StringName in TIER_ROWS:
		_place_row(by_tier[tier], TIER_ROWS[tier])


func _place_row(ids: Array, z: float) -> void:
	var n := ids.size()
	for i in n:
		var id: StringName = ids[i]
		var pedestal: Pickup = PEDESTAL_SCRIPT.new()
		pedestal.what = &"relic"
		pedestal.value = id
		pedestal.position = Vector3((i - (n - 1) * 0.5) * ROW_SPACING, PEDESTAL_Y, z)
		add_child(pedestal)


func _add_hud() -> void:
	var hud: Node = load("res://game/ui/hud.tscn").instantiate()
	hud.player = player
	add_child(hud)


func _add_help() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var label := Label.new()
	label.text = "WHITE ROOM   E: take relic   F1: creative   F5: reset"
	label.position = Vector2(16, 14)
	label.add_theme_color_override(&"font_color", Color(0.18, 0.18, 0.2))
	label.add_theme_font_size_override(&"font_size", 16)
	layer.add_child(label)
