class_name TkTrigger
extends TkDevice
## Switches other devices by itself: an unattended trap. PRESSURE senses a body resting on the part's +Y face,
## PROXIMITY anything within `radius`. It switches the devices of `targets`, or with none set every other device in
## its build (a trigger never switches a trigger), on while something is sensed and off again `hold` seconds after.

signal triggered(body: Node3D)
signal released

enum Sense { PRESSURE, PROXIMITY }

@export var sense := Sense.PRESSURE
@export var radius := 4.0 ## PROXIMITY: from the part's centre
@export var plate := Vector3(1.0, 0.2, 1.0) ## PRESSURE: the box sensed, sitting on `plate_at`
@export var plate_at := Vector3(0.0, 0.5, 0.0) ## PRESSURE: the middle of the pressed face, in the part's frame
@export var min_mass := 0.0 ## PRESSURE: lighter rigid bodies do not press it; a character always does
@export var group: StringName ## only bodies in this group count; empty = any rigid body or character
@export_flags_3d_physics var mask := 0xffffffff
@export var hold := 0.5 ## seconds it stays on after the last thing left
@export var latch := false ## once triggered, stays on
@export var targets: Array[TkDevice] = []

var pressed := false
var _left := 0.0
var _box := BoxShape3D.new()


func wears_now() -> bool:
	return false


func tk_tick(dt: float) -> void:
	var b := _sensed()
	if b:
		_left = hold
		if not pressed:
			pressed = true
			_switch(true)
			triggered.emit(b)
			spend(1.0)
	elif pressed and not latch:
		_left -= dt
		if _left <= 0.0:
			tk_stop()


func tk_stop() -> void:
	if pressed:
		pressed = false
		_switch(false)
		released.emit()


func _sensed() -> Node3D:
	_query.collision_mask = mask
	_query.exclude = [island.get_rid()]
	if sense == Sense.PROXIMITY:
		_shape.radius = radius
		_query.shape = _shape
		_query.transform = Transform3D(Basis(), part.global_position)
	else:
		_box.size = plate
		_query.shape = _box
		_query.transform = part.global_transform.orthonormalized() * Transform3D(Basis(), plate_at + Vector3.UP * plate.y * 0.5)
	for hit in TkDevice.rigid_hits(part.get_world_3d().direct_space_state, _query, true): # terrain can fill the hits
		var b := hit.collider as Node3D
		if not (b is RigidBody3D or b is CharacterBody3D) or (group and not b.is_in_group(group)):
			continue
		if sense == Sense.PRESSURE and b is RigidBody3D and b.mass < min_mass:
			continue
		return b
	return null


func _switch(on: bool) -> void:
	var list: Array = targets.filter(is_instance_valid)
	if targets.is_empty():
		for q: RigidBody3D in bonds.get_parts(part):
			for c in q.get_children():
				if c is TkDevice and not c is TkTrigger:
					list.append(c)
	for d: TkDevice in list:
		d.active = on
