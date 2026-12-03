extends RigidBody3D
## A salvage crate: holds one device (meta `contents`), opened by hand or broken open by a hard blow.

const BREAK := 8.0 ## m/s of impact that bursts it


func _ready() -> void:
	add_to_group(&"loot")
	add_to_group(&"kept")
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(func(_b: Node) -> void:
		if linear_velocity.length() > BREAK:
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
