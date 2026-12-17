class_name RunState
extends Node
## Whether the run is won or lost. Lost, once, at the first death; won at the rescue when it is not lost.

signal won
signal lost(reason: StringName)

@export var clock: RunClock

var over := false


func _ready() -> void:
	clock.rescued.connect(_win)


## A player to watch.
func watch_player(p: Player) -> void:
	p.died.connect(_lose.bind(&"died").unbind(1))


func _win() -> void:
	if not over:
		over = true
		won.emit()


func _lose(why: StringName) -> void:
	if over:
		return
	over = true
	lost.emit(why)
