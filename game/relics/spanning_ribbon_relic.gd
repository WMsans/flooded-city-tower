class_name SpanningRibbonRelic
extends Relic
## Rare geometry relic: extrudes a solid walkway along a shot's flight path.


func id() -> StringName:
	return &"spanning_ribbon"


func title() -> String:
	return "Spanning Ribbon"


func blurb() -> String:
	return "Extrudes solid bridges across mid-air gaps."


func tier() -> StringName:
	return &"rare"


func on_shot(shot: Shot) -> void:
	shot.ribbon_len = 8.0 + 4.0 * float(stacks - 1)
