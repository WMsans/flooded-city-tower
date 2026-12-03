class_name TowerCull
extends Node
## The flood's floor: parts wholly CULL_DEPTH under the water go, so a tower can climb forever at a flat cost. Before
## anything goes, every anchored part that crosses the waterline is pinned itself, so a healthy tower never falls
## because its drowned foot was taken away. Nothing held or stood on is removed. Sweeps every few seconds.

const CULL_DEPTH := 8.0
const EVERY := 10.0 ## seconds between sweeps

@export var city: CityWorld

var _clock := 0.0


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock >= EVERY:
		_clock = 0.0
		sweep()


## Pins what crosses the waterline, removes what is deep under it. The number of parts removed.
func sweep() -> int:
	var level := city.flood.level
	var bonds := city.bonds
	var parts: Array[RigidBody3D] = []
	for n in city.parts.get_children():
		if n is RigidBody3D and not n.is_queued_for_deletion():
			parts.append(n)
	for p in parts:
		var box := _box(p)
		if box.position.y < level and box.end.y > level and bonds.is_anchored(p) and not p.has_meta(&"kept_frozen"):
			bonds.set_anchored(p, true)
	var keep := {}
	for pl in get_tree().get_nodes_in_group(&"player"):
		keep.merge(Support.chain(pl, bonds))
		var under := (pl as Player).floor_collider()
		if under:
			keep[under] = true
	var cut := []
	var gone: Array[RigidBody3D] = []
	for p in parts:
		var body := bonds.body_of(p)
		if _box(p).end.y >= level - CULL_DEPTH or p.has_meta(&"tk_held") or (body and (body.has_meta(&"tk_held") or keep.has(body))) or keep.has(p):
			continue
		for n: RigidBody3D in bonds.get_bonds(p):
			cut.append([p, n])
		gone.append(p)
	bonds.unbond_pairs(cut) # one regroup for all of them
	for p in gone:
		var f := city.bridge.fragment_of(p)
		if f:
			city.world.release_fragment(f)
		p.queue_free()
	return gone.size()


func _box(p: RigidBody3D) -> AABB:
	var xf := city.bonds.get_part_transform(p)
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
