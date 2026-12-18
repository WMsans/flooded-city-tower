extends CanvasLayer
## The local player's HUD: crosshair, reticle prompts, and what the tank holds: the material there is most of, the total
## and a dot for each state it carries.

const SHOWS := 0.3 ## a state above this gets its dot
const HOT := 100.0 ## degrees C: the temperature's own mark
const DOTS := {
	&"temperature": "ff4030", &"fire_strength": "ff9a20", &"wetness": "3d8bff",
	&"oil": "8a7a30", &"frost": "a8ecff", &"charge": "ffe93d",
}

@export var player: Player

@onready var _prompts: ReticlePrompts = $ReticlePrompts
@onready var _readout: RichTextLabel = $Readout

var _materials := Mat.set_().materials


func _ready() -> void:
	_prompts.set_prompts([], false)


func _process(_dt: float) -> void:
	var tank := player.sprayer.tank
	var text := "-"
	if not tank.empty():
		var m := tank.dominant()
		var state := tank.state_of(m)
		text = "%s %d" % [_materials[m].resource_name, tank.total()]
		for f: StringName in DOTS:
			if float(state.get(f, 0.0)) > (HOT if f == &"temperature" else SHOWS):
				text += " [color=#%s]\u2022[/color]" % DOTS[f]
	if text != _readout.text:
		_readout.text = text
