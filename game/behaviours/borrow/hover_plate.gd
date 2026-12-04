extends Borrow
## Hover plate: holds while the piece it is glued to is charged, lets go when it is not. On a piece that does not
## conduct, its own switch rules.

const CONDUCTS: Array[int] = [Mat.STEEL, Mat.RUSTED_STEEL, Mat.WATER]


func _init() -> void:
	mouth = Vector3.DOWN


func tick(s: Dictionary, _span: float) -> void:
	if s.is_empty() or device.is_burned_out():
		return
	if CONDUCTS.has(s.material) or s.state.wetness > ChemBody.WRITE:
		device.active = s.state.charge > ChemBody.WRITE or states.chem.charged > ChemBody.WRITE
