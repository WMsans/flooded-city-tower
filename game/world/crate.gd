extends RigidBody3D
## A salvage crate: holds one device (meta `contents`), opened by hand or broken open by a hard blow.

const BREAK := 8.0 ## m/s of impact that bursts it
const SHELL := 1.2 ## metres across the space where a blow is felt (the crate is 0.9)


func _ready() -> void:
	add_to_group(&"loot")
	add_to_group(&"kept")
	# A shell a little bigger than the crate feels a blow before the solver has taken the speed out of it.
	var shell := Area3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3.ONE * SHELL
	shell.add_child(cs)
	add_child(shell)
	shell.body_entered.connect(func(b: Node) -> void:
		var theirs := (b as RigidBody3D).linear_velocity if b is RigidBody3D else Vector3.ZERO
		if b != self and (linear_velocity - theirs).length() > BREAK: # relative: an anchored crate is hit, it never moves
			open.call_deferred())


func open() -> Node3D:
	if is_queued_for_deletion():
		return null
	var what: StringName = get_meta(&"contents", &"fan")
	var d := DeviceTable.scene(what).instantiate() as RigidBody3D
	d.add_to_group(&"kept")
	get_parent().add_child(d)
	d.global_transform = global_transform
	queue_free()
	return d
