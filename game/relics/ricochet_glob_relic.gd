class_name RicochetGlobRelic
extends Relic
## Rare geometry relic: shots bounce off terrain before fusing, leaving a stepping-pad on each bounce.


func id() -> StringName:
	return &"ricochet_glob"


func title() -> String:
	return "Ricochet Glob"


func blurb() -> String:
	return "Shots bounce off walls, painting stepping-pads."


func tier() -> StringName:
	return &"rare"


func on_shot(shot: Shot) -> void:
	shot.bounces += stacks
