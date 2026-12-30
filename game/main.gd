extends Node3D
## One run: the city, whoever plays, the clock and what decides the end.

@onready var city: CityWorld = $City
@onready var player: Player = $Player
@onready var clock: RunClock = $RunClock
@onready var state: RunState = $RunState

var wreck: RigidBody3D ## what the run starts on
var _start_at: Vector3


func _ready() -> void:
	clock.flood = city.flood
	clock.city = city
	_start_at = Start.find(city.generator)
	city.ready_box = AABB(_start_at + Vector3(-8, -14, -8), Vector3(16, 16, 16)) # the pad can be out of the player's sight
	var relic_at := Start.aim_target(city.generator)
	city.visible_ready_box = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8)).expand(relic_at).grow(4.0)
	player.position = _start_at + Vector3(0, 1.2, 0)
	player.city = city
	var weather := Weather.new()
	weather.name = &"Weather"
	weather.city = city
	weather.clock = clock
	add_child(weather)
	$Atmosphere.weather = weather
	state.watch_player(player)
	state.won.connect(_end.bind(&"won"))
	state.lost.connect(_end)
	clock.phase_changed.connect(_on_phase_changed)
	city.ready_to_play.connect(_start)


func _start() -> void:
	wreck = Start.wreck(city, _start_at)
	player.look_at_point(Start.aim_target(city.generator))
	player.active = true
	clock.start()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"restart"):
		restart(true)


func _end(how: StringName) -> void:
	var screen: Node = load("res://game/run/end_screen.tscn").instantiate()
	add_child(screen)
	screen.again.connect(restart)
	screen.show_end(how, city.run_seed)


func _on_phase_changed(phase: int) -> void:
	if phase == RunClock.DAWN:
		for p: Player in get_tree().get_nodes_in_group(&"player"):
			if p.state != Player.DEAD:
				p.heal_full()


## A new run in this one's place, on the same seed or a new one. The new run.
func restart(same_seed: bool) -> Node:
	_reset_run()
	var fresh: Node = load("res://game/main.tscn").instantiate()
	(fresh.get_node("City") as CityWorld).run_seed = city.run_seed if same_seed else _new_seed(city.run_seed)
	var parent := get_parent()
	parent.remove_child(self) # leave the tree now: the fresh run must not wire to this one before it frees
	queue_free()
	parent.add_child.call_deferred(fresh)
	return fresh


## Clears every run-scoped registry so nothing of this run outlives it, even for the frame it is freed.
func _reset_run() -> void:
	city.built.clear()
	city.charged_rubber.clear()
	city.erosion.clear()
	city.sea_ice.clear()
	var weather := get_node_or_null(^"Weather") as Weather
	if weather != null:
		weather.clear()
	var atmo := get_node_or_null(^"Atmosphere") as AtmosphereDirector
	if atmo != null:
		atmo.clear()
	Sight.reach = INF
	clock.rise_scale = 1.0


static func _new_seed(old: int) -> int:
	var s := randi()
	return s if s != old else s + 1
