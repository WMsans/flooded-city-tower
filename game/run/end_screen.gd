extends CanvasLayer
## What is said when a run ends: how, the seed, and the two ways to go again.

signal again(same_seed: bool)

const SAYS := {&"won": "Dawn. The Core held.", &"drowned": "The Core went under.", &"destroyed": "The Core was torn apart.",
	&"downed": "Down twice in one night."}


func show_end(how: StringName, run_seed: int) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Panel/Box/Title.text = SAYS.get(how, String(how))
	$Panel/Box/Seed.text = "seed %d" % run_seed
	$Panel/Box/Same.pressed.connect(func() -> void: again.emit(true))
	$Panel/Box/New.pressed.connect(func() -> void: again.emit(false))
	visible = true
