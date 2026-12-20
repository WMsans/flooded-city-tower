class_name CompactorCoreRelic
extends Relic
## Hardens sprayed builds one tier (foam and soft matter to Timber, Timber/Ice to Concrete) and makes every shot sink
## on bare open sea, though it can still be sprayed onto an existing hull.


func id() -> StringName:
	return &"compactor_core"


func title() -> String:
	return "Compactor Core"


func blurb() -> String:
	return "Auto-hardens builds to Concrete—cannot seed rafts."


func tier() -> StringName:
	return &"chaotic"


func modify(stat: StringName, v: float) -> float:
	return v * (1.5 + 0.25 * float(stacks - 1)) if stat == Stats.SHOT_RADIUS else v


func on_shot(shot: Shot) -> void:
	shot.material = _harden(shot.material)
	shot.sinks = true


func _harden(mat: int) -> int:
	if mat == Mat.WATER:
		return mat
	var defs := Mat.set_().materials
	if mat < 0 or mat >= defs.size():
		return mat
	var hardness: int = defs[mat].hardness
	if hardness <= 1:
		return Mat.TIMBER
	if hardness == 2:
		return Mat.CONCRETE
	return mat
