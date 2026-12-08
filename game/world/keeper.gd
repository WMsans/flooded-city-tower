class_name Keeper
extends Node
## Keeps loose things from falling through terrain that is not there: terrain only has collision near a player, so a
## loose body in group `kept` is frozen while its ground has none and let go again when it has. A welded build is
## held by anchoring one of its parts (meta kept_anchored), and let go the same way; a build the player anchored is
## left as it is. Anything in the water is left alone: the flood holds it up.

@export var city: CityWorld

var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock < 0.25:
		return
	_clock = 0.0
	var seen := {} # builds already looked at, by their first part
	for n in get_tree().get_nodes_in_group(&"kept"):
		var b := n as RigidBody3D
		if b == null or b.has_meta(&"tk_held"):
			continue
		var parts: Array = city.bonds.get_parts(b)
		if parts.is_empty():
			_keep_single(b)
		elif not seen.has(parts[0]):
			seen[parts[0]] = true
			_keep_build(parts)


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


func _keep_build(parts: Array) -> void:
	var body := city.bonds.body_of(parts[0])
	if body and body.has_meta(&"tk_held"):
		return
	var ours: Array = parts.filter(func(p: RigidBody3D) -> bool: return p.has_meta(&"kept_anchored"))
	var afloat := parts.any(func(p: RigidBody3D) -> bool: return city.flood.depth_at(p.global_position) > -0.5)
	var ready := afloat or parts.all(_ready_under)
	if not ready and ours.is_empty():
		if parts.any(func(p: RigidBody3D) -> bool: return city.bonds.is_anchored(p)):
			return # pinned by the player: it holds itself
		parts[0].set_meta(&"kept_anchored", true)
		city.bonds.set_anchored(parts[0], true)
	elif ready:
		for p: RigidBody3D in ours:
			p.remove_meta(&"kept_anchored")
			city.bonds.set_anchored(p, false)
