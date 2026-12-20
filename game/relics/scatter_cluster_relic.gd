class_name ScatterClusterRelic
extends Relic
## Rare geometry relic: splits each pull into a fan of smaller pellets for 1.5x the total shot cost.


func id() -> StringName:
	return &"scatter_cluster"


func title() -> String:
	return "Scatter Cluster"


func blurb() -> String:
	return "Splits every spray into a wide multi-pellet fan."


func tier() -> StringName:
	return &"rare"


func on_shot(shot: Shot) -> void:
	shot.pellets += 2 * stacks
	shot.cost = maxi(1, roundi(float(shot.cost) * 1.5))
