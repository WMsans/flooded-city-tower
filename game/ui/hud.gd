extends CanvasLayer
## The local player's HUD: crosshair, reticle prompts, and what the sprayer holds: a line a chamber with its material,
## amount and a dot for each state it carries, the active one marked; then the nozzle and the pressure tier.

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
	var sprayer := player.sprayer
	var lines := PackedStringArray()
	for i in sprayer.chambers.size():
		var chamber := sprayer.chambers[i]
		var line := "> " if i == sprayer.active else "  "
		if chamber.empty():
			line += "-"
		else:
			line += "%s %d" % [_materials[chamber.material].resource_name, chamber.amount]
			for f: StringName in DOTS:
				if float(chamber.state.get(f, 0.0)) > (HOT if f == &"temperature" else SHOWS):
					line += " [color=#%s]\u2022[/color]" % DOTS[f]
		lines.append(line)
	lines.append(String(sprayer.nozzle).capitalize())
	lines.append("P%d" % sprayer.pressure)
	var text := "\n".join(lines)
	if text != _readout.text:
		_readout.text = text
