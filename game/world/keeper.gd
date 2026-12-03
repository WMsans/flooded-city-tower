class_name Keeper
extends Node
## Keeps loose things from falling through terrain that is not there: terrain only has collision near a player, so a
## loose single body in group `kept` is frozen while its ground has none and let go again when it has. Anything in
## the water is left alone: the flood holds it up.
## ponytail: welded builds are not kept (freezing a part anchors its build); a build left far from every player on
## terrain can fall through. Keep whole builds when that bites.

@export var city: CityWorld

var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock < 0.25:
		return
	_clock = 0.0
	for n in get_tree().get_nodes_in_group(&"kept"):
		var b := n as RigidBody3D
		if b == null or b.has_meta(&"tk_held") or not city.bonds.get_bonds(b).is_empty():
			continue
		var afloat := city.flood.depth_at(b.global_position) > -0.5 # the water holds it, not the ground
		var ready := afloat or city.world.is_area_ready(AABB(b.global_position - Vector3(1.5, 3, 1.5), Vector3(3, 4, 3)), true)
		if not ready and not b.freeze:
			b.freeze = true
			b.set_meta(&"kept_frozen", true)
		elif ready and b.has_meta(&"kept_frozen"):
			b.remove_meta(&"kept_frozen")
			b.freeze = false
