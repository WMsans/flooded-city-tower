extends Borrow
## Fan: blows whatever element is at its back out of its front, and pushes light things (its WindCone).

var _base := -1.0


func _init() -> void:
	mouth = Vector3.FORWARD # its back: the air leaves by +Z


func tick(s: Dictionary, _span: float) -> void:
	var wind := device.part.get_node_or_null(^"Wind") as WindCone
	if wind == null:
		return
	if _base < 0.0:
		_base = wind.strength
	wind.strength = _base * states.factor
	wind.carry = carried(s.get("state", {}))


## The element a wind takes from what it blows past.
static func carried(st: Dictionary) -> Dictionary:
	if st.is_empty():
		return {}
	if st.burning or st.temperature > DeviceStates.HOT:
		return {"temperature": 450.0, "fire_strength": 1.0}
	if st.frost > 0.5 or st.temperature < -10.0:
		return {"temperature": -60.0}
	if st.wetness > 0.5:
		return {"wetness": 1.0}
	return {}
