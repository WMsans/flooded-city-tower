class_name RunState
extends Node
## Whether the run is won or lost. Lost, once, when a Core drowns or is destroyed, or when a player goes down a second
## time in one night; won at dawn when it is not lost.

signal won
signal lost(reason: StringName)

@export var clock: RunClock

var over := false
var downs := 0 ## falls since the last dawn


func _ready() -> void:
	clock.phase_changed.connect(_on_phase)


## A Core to watch.
func watch_core(core: TowerCore) -> void:
	core.lost.connect(_lose)


## A player to watch.
func watch_player(p: Player) -> void:
	p.went_down.connect(down)


## A player went down: the second time before dawn ends the run.
func down(_p: Player) -> void:
	downs += 1
	if downs >= 2:
		_lose(&"downed")


func _on_phase(phase: int) -> void:
	if phase != RunClock.DAWN:
		return
	if not over:
		over = true
		won.emit()
	downs = 0


func _lose(why: StringName) -> void:
	if over:
		return
	over = true
	lost.emit(why)
