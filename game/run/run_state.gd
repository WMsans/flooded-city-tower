class_name RunState
extends Node
## Whether the run is won or lost. Lost, once, when a player goes down a second time in the run, or at dusk or by
## night on the last night (the rescue does not wait for one who is down); won at the rescue when it is not lost.

signal won
signal lost(reason: StringName)

@export var clock: RunClock

var over := false
var downs := 0 ## falls this run


func _ready() -> void:
	clock.rescued.connect(_win)


## A player to watch.
func watch_player(p: Player) -> void:
	p.went_down.connect(down)


## A player went down: the second time ends the run.
func down(_p: Player) -> void:
	downs += 1
	if downs >= 2:
		_lose(&"downed")
	elif clock.night == RunClock.NIGHTS and clock.phase in [RunClock.DUSK, RunClock.NIGHT]:
		_lose(&"last")


func _win() -> void:
	if not over:
		over = true
		won.emit()


func _lose(why: StringName) -> void:
	if over:
		return
	over = true
	lost.emit(why)
