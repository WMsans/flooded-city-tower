extends Borrow
## Balloon: lift from the temperature under it. Hot air rises into it (a fire marker the balloon heats from, as from
## a burner); over frost it can barely lift itself.

const UNDER := 4.0 ## metres it feels down
const WARM := 100.0 ## degrees under it that heat it
const COLD := -10.0

var _fire: Node3D


func _init() -> void:
	mouth = Vector3.DOWN
	reach = UNDER


func factor(s: Dictionary) -> float:
	return 0.15 if s.get("state", {}).get("temperature", 20.0) < COLD else 1.0


func tick(s: Dictionary, _span: float) -> void:
	var warm: bool = s.get("state", {}).get("temperature", 20.0) > WARM
	if warm and _fire == null:
		_fire = Node3D.new()
		_fire.name = &"HotAir"
		states.city.add_child(_fire)
	if _fire:
		if warm:
			_fire.add_to_group(&"tk_fire")
			_fire.global_transform = Transform3D(Basis.looking_at(Vector3.UP, Vector3.FORWARD), (device as Balloon)._envelope_at() + Vector3.DOWN * 1.0)
		else:
			_fire.remove_from_group(&"tk_fire")


func _exit_tree() -> void:
	if _fire:
		_fire.queue_free()
