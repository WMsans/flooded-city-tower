extends Node3D
## Standalone white test room: superflat floor, two walls, a pond, every relic on reusable pedestals, and all toys.

const PEDESTAL_SCENE := preload("res://game/debug/relic_pedestal.tscn")
const TIER_ROWS := {&"common": -34.0, &"uncommon": -30.0, &"rare": -26.0, &"chaotic": -22.0}
const STARTER_ROW := -38.0
const ROW_SPACING := 2.4
const PEDESTAL_Y := 0.4
const SPAWN := Vector3(0, 0.5, 0)
const LOOK_AT := Vector3(0, 1.4, -30)
const SCATTER_TOY_ROW := -10.0
const LANDMARK_TOY_ROW := -14.0
const TOY_Y := 0.12
# Reactive scatter toys are kept two steps apart: rubber_pad buffers the fuel drum from fire and sparks.
const SCATTER_TOY_ORDER: Array[StringName] = [&"brazier", &"rubber_pad", &"fuel_drum", &"cryo_tank", &"spark_box"]
const LANDMARK_TOY_ORDER: Array[StringName] = [&"embers", &"cryo", &"mast", &"boiler"]

@onready var city: CityWorld = $City
@onready var player: Player = $Player
@onready var toys: Node3D = $Toys


func _ready() -> void:
	_style_room()
	player.city = city
	player.position = SPAWN
	city.ready_to_play.connect(_start)
	_place_pedestals()
	_place_toys()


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
		var pedestal := PEDESTAL_SCENE.instantiate() as Pickup
		pedestal.what = &"relic"
		pedestal.value = id
		pedestal.position = Vector3((i - (n - 1) * 0.5) * ROW_SPACING, PEDESTAL_Y, z)
		add_child(pedestal)


func _place_toys() -> void:
	_place_toy_row(ToyProps.SCENES, SCATTER_TOY_ORDER, SCATTER_TOY_ROW)
	_place_toy_row(Landmarks.SCENES, LANDMARK_TOY_ORDER, LANDMARK_TOY_ROW)


func _place_toy_row(scenes: Dictionary, order: Array[StringName], z: float) -> void:
	var kinds: Array[StringName] = order.duplicate()
	for kind: StringName in scenes:
		if not kinds.has(kind):
			kinds.append(kind)
	var n := kinds.size()
	for i in n:
		var kind: StringName = kinds[i]
		if not scenes.has(kind):
			continue
		var toy := (scenes[kind] as PackedScene).instantiate() as ToyProp
		toy.position = Vector3((i - (n - 1) * 0.5) * ROW_SPACING, TOY_Y, z)
		toy.setup(city, Vector3.FORWARD)
		toys.add_child(toy)
