extends Borrow
## Steering stick: it drives every device in its build already; its button (primary, while ridden) pulses them all:
## each runs for a moment and goes back to how it was.

const PULSE := 0.3 ## seconds


func _init() -> void:
	mouth = Vector3.ZERO


func _physics_process(_dt: float) -> void:
	if is_instance_valid(device) and device.island and (device as SteeringStick)._ridden() and Input.is_action_just_pressed(&"primary"):
		pulse()


func pulse() -> void:
	var was := {}
	for q: RigidBody3D in device.bonds.get_parts(device.part):
		for c in q.get_children():
			if c is TkDevice and c != device and not c is TkTrigger and not c.is_burned_out():
				was[c] = c.active
				c.active = true
	get_tree().create_timer(PULSE, true, true).timeout.connect(_end.bind(was))


static func _end(was: Dictionary) -> void:
	for d: TkDevice in was:
		if is_instance_valid(d):
			d.active = was[d]
