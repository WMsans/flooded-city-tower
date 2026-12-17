extends Node3D
## One run: the city, whoever plays, the clock and what decides the end.

@onready var city: CityWorld = $City
@onready var player: Player = $Player
@onready var clock: RunClock = $RunClock
@onready var state: RunState = $RunState
@onready var swarm: Swarm = $Swarm

var wreck: RigidBody3D ## what the run starts on
var _start_at: Vector3


func _ready() -> void:
	clock.flood = city.flood
	_start_at = Start.find(city.generator)
	city.ready_box = AABB(_start_at + Vector3(-8, -14, -8), Vector3(16, 16, 16)) # the pad can be out of the player's sight
	player.position = _start_at + Vector3(0, 1.2, 0)
	player.city = city
	var weather := Weather.new()
	weather.name = &"Weather"
	weather.city = city
	weather.clock = clock
	add_child(weather)
	$Sky.weather = weather
	state.watch_player(player)
	player.went_down.connect(_on_down)
	state.won.connect(_end.bind(&"won"))
	state.lost.connect(_end)
	city.ready_to_play.connect(_start)
	clock.phase_changed.connect(_on_phase)


func _on_phase(phase: int) -> void:
	if phase == RunClock.NIGHT:
		swarm.night = clock.durations[RunClock.NIGHT]
		swarm.begin(clock.night)
	elif phase == RunClock.DAWN:
		swarm.retreat()
		for p: Player in get_tree().get_nodes_in_group(&"player"):
			p.wake()


## Down at dusk or by night: the night is skipped, and its whole rise comes at once.
func _on_down(_p: Player) -> void:
	if clock.phase == RunClock.DUSK or clock.phase == RunClock.NIGHT:
		clock.skip_to_dawn()


func _start() -> void:
	wreck = Start.wreck(city, _start_at)
	player.active = true
	var loot := Loot.new()
	loot.city = city
	city.add_child(loot)
	var hud: Node = load("res://game/ui/hud.tscn").instantiate()
	hud.player = player
	add_child(hud)
	clock.start()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"restart"):
		restart(true)


func _end(how: StringName) -> void:
	var screen: Node = load("res://game/run/end_screen.tscn").instantiate()
	add_child(screen)
	screen.again.connect(restart)
	screen.show_end(how, city.run_seed)


## A new run in this one's place, on the same seed or a new one. The new run.
func restart(same_seed: bool) -> Node:
	var fresh: Node = load("res://game/main.tscn").instantiate()
	(fresh.get_node("City") as CityWorld).run_seed = city.run_seed if same_seed else _new_seed(city.run_seed)
	var parent := get_parent()
	queue_free()
	parent.add_child.call_deferred(fresh)
	return fresh


static func _new_seed(old: int) -> int:
	var s := randi()
	return s if s != old else s + 1
