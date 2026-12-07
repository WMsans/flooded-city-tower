extends RigidBody3D
## A salvage crate: holds one device (meta `contents`), opened by hand or broken open by a hard blow.

const BREAK := 8.0 ## m/s of impact that bursts it
const SHELL := 1.5 ## metres across the space where a blow is felt (the crate is 0.9)

var _shell: Area3D


func _ready() -> void:
	add_to_group(&"loot")
	add_to_group(&"kept")
	# A shell a little bigger than the crate: what is inside it is looked at every step, while it still has its speed
	# (an overlap is reported a step late, and by the time of a contact the solver has taken the speed out of it).
	# ponytail: a body faster than ~20 m/s can cross the 0.3 m margin and hit in one step unseen; sweep it if guns need it.
	_shell = Area3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3.ONE * SHELL
	_shell.add_child(cs)
	_shell.collision_mask = 1 | 4 | TerrainDebris.DEBRIS_LAYER # parts, climbers, flying debris: not the player
	add_child(_shell)


func _physics_process(_dt: float) -> void:
	for b in _shell.get_overlapping_bodies():
		var theirs := (b as RigidBody3D).linear_velocity if b is RigidBody3D else Vector3.ZERO
		if b != self and (linear_velocity - theirs).length() > BREAK: # relative: an anchored crate is hit, it never moves
			open.call_deferred()
			return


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
