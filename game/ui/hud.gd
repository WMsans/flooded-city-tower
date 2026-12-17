extends CanvasLayer
## The local player's HUD: crosshair and reticle prompts.

@export var player: Player

@onready var _prompts: ReticlePrompts = $ReticlePrompts


func _ready() -> void:
	_prompts.set_prompts([], false)
