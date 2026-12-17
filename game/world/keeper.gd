class_name Keeper
extends Node
## Keeps loose things from falling through terrain that is not there: terrain only has collision near a player, so a
## loose body in group `kept` is frozen while its ground has none and let go again when it has. Anything in the water
## is left alone: the flood holds it up.

@export var city: CityWorld

var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock < 0.25:
		return
	_clock = 0.0
	for n in get_tree().get_nodes_in_group(&"kept"):
		var b := n as RigidBody3D
		if b and not b.is_queued_for_deletion():
			_keep_single(b)


func _world_box(b: RigidBody3D) -> AABB:
	var xf := b.global_transform
	var m: MeshInstance3D = b.get_node_or_null(^"VoxelMesh")
	if m:
		return xf * m.get_aabb()
	var box := AABB()
	var first := true
	for o in b.get_shape_owners():
		for i in b.shape_owner_get_shape_count(o):
			var sb: AABB = xf * (b.shape_owner_get_transform(o) * b.shape_owner_get_shape(o, i).get_debug_mesh().get_aabb())
			box = sb if first else box.merge(sb)
			first = false
	return box if not first else AABB(b.global_position, Vector3.ZERO)


func _ready_under(b: RigidBody3D) -> bool:
	var box := _world_box(b)
	if city.flood.depth_at(Vector3(b.global_position.x, box.position.y, b.global_position.z)) > -0.5:
		return true
	var pad := Vector3(maxf(box.size.x, 3.0), 4.0, maxf(box.size.z, 3.0))
	var center := box.get_center()
	var ground := AABB(Vector3(center.x - pad.x * 0.5, box.position.y - 3.0, center.z - pad.z * 0.5), pad)
	return city.world.is_area_ready(ground, true)


func _keep_single(b: RigidBody3D) -> void:
	var ready := _ready_under(b)
	if not ready and not b.freeze:
		b.freeze = true
		b.set_meta(&"kept_frozen", true)
	elif ready and b.has_meta(&"kept_frozen"):
		b.remove_meta(&"kept_frozen")
		b.freeze = false
