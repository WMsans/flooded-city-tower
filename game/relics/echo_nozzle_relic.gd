class_name EchoNozzleRelic
extends Relic
## Rare geometry relic: fires free delayed phantom echoes of each shot.


func id() -> StringName:
	return &"echo_nozzle"


func title() -> String:
	return "Echo Nozzle"


func blurb() -> String:
	return "Fires free delayed phantom echo shots."


func tier() -> StringName:
	return &"rare"


func on_shot(shot: Shot) -> void:
	shot.echoes += stacks
