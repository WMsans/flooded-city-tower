class_name TowerCull
extends Node
## The flood's floor: bodies wholly CULL_DEPTH under the water go, so a tower can climb forever at a flat cost. Nothing
## a player stands on is removed. Sweeps every few seconds.

const CULL_DEPTH := 8.0
const EVERY := 10.0 ## seconds between sweeps

@export var city: CityWorld

var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock >= EVERY:
		_clock = 0.0
		sweep()


## Frees every body wholly CULL_DEPTH under the flood unless a player stands on it. Returns the count removed.
func sweep() -> int:
	var level := city.flood.level
	var keep := {}
	for pl in get_tree().get_nodes_in_group(&"player"):
		var under := (pl as Player).floor_collider()
		if under:
			keep[under] = true
	var removed := 0
	for n in city.parts.get_children():
		var b := n as RigidBody3D
		if b == null or b.is_queued_for_deletion() or keep.has(b):
			continue
		if _box(b).end.y >= level - CULL_DEPTH:
			continue
		var f := city.bodies.fragment_of(b)
		if f:
			city.world.release_fragment(f)
		b.queue_free()
		removed += 1
	return removed


func _box(p: RigidBody3D) -> AABB:
	var xf := p.global_transform
	var m: MeshInstance3D = p.get_node_or_null(^"VoxelMesh")
	if m:
		return xf * m.get_aabb()
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	var first := true
	for o in p.get_shape_owners():
		for i in p.shape_owner_get_shape_count(o):
			var b: AABB = xf * (p.shape_owner_get_transform(o) * p.shape_owner_get_shape(o, i).get_debug_mesh().get_aabb())
			box = b if first else box.merge(b)
			first = false
	return box
