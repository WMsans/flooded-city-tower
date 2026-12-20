## Disabled on fiery exploded blasts: every oil coat now detonates on fire after 0.4 s, so splattering oil into
## explode_from's 800 C rim would self-detonate every fuel drum into a second ~12.25 m blast wave. Kept as a
## node/class for CityWorld and future non-fiery break hooks.
class_name OilSplatter
extends Node

var city: CityWorld


func _ready() -> void:
	pass


func _on_exploded(_at: Vector3, _radius: float, _info: Dictionary) -> void:
	pass
