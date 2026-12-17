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


func _ready_under(b: Node3D) -> bool:
	return city.flood.depth_at(b.global_position) > -0.5 \
		or city.world.is_area_ready(AABB(b.global_position - Vector3(1.5, 3, 1.5), Vector3(3, 4, 3)), true)


func _keep_single(b: RigidBody3D) -> void:
	var ready := _ready_under(b)
	if not ready and not b.freeze:
		b.freeze = true
		b.set_meta(&"kept_frozen", true)
	elif ready and b.has_meta(&"kept_frozen"):
		b.remove_meta(&"kept_frozen")
		b.freeze = false
