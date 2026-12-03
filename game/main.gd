extends Node3D
## The game: one city and whoever plays in it.

@onready var city: CityWorld = $City
@onready var player: Player = $Player


func _ready() -> void:
	var at := city.generator.get_spawn_points(&"player")
	player.position = at[0]
	player.city = city
	city.ready_to_play.connect(_start)


func _start() -> void:
	player.active = true
