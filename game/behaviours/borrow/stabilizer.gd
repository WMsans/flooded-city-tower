extends Borrow
## Stabilizer: frozen, it locks its build's angle where it is.

var _locked: RigidBody3D


func _init() -> void:
	mouth = Vector3.ZERO


func tick(_s: Dictionary, _span: float) -> void:
	var lock := states.chem.frozen > ChemBody.WRITE and device.island != null
	if lock and _locked != device.island:
		_unlock()
		_locked = device.island
		_locked.angular_velocity = Vector3.ZERO
		_locked.lock_rotation = true
	elif not lock:
		_unlock()


func _unlock() -> void:
	if is_instance_valid(_locked):
		_locked.lock_rotation = false
	_locked = null


func _exit_tree() -> void:
	_unlock()
