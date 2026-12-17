class_name Swimmer
extends Mutant
## The hunter in the water, from the second night: it never climbs. It takes a swimmer and drags them under, or gets
## under a hull with someone on it and hauls it down, unless its underside is slick.

const SPEED := 4.5 ## m/s: faster than a player swims
const DRAG_SPEED := 2.0 ## m/s a player in its grip goes down at
const GRIP_FOR := 3.0
const REST := 3.0 ## seconds after a grip before it takes hold again, so a player can come up for air
const SINK_PULL := 4000.0 ## N it hauls a hull down with
const HANG := 0.35 ## metres under a hull's bottom it hangs
const LATCH := 1.0 ## metres from there it has hold

var _grip := 0.0 ## seconds left of its hold on a player
var _rest := 0.0
var _hull: RigidBody3D ## the one it is after: it does not bump into it, or it would shove it up


func _move(dt: float) -> void:
	_rest -= dt
	var depth := city.flood.depth_at(global_position) if city else -1.0
	if mode == STUNNED or _loose > 0.0 or depth < 0.0: # shocked, knocked off or out of the water: it flies, or flops
		_let_go()
		if mode != STUNNED:
			mode = LOOSE
			gravity_scale = 1.0 if depth < 0.0 else 0.0
		return
	mode = SWIM
	gravity_scale = 0.0
	var p := target as Player
	if _grip > 0.0:
		_grip -= dt
		if p and _swimming(p) and global_position.distance_to(p.global_position) < BITE_REACH * 2.0: # jetting clear breaks it
			p.drag(DRAG_SPEED)
			linear_velocity = ((p.global_position - global_position) * 8.0).limit_length(SPEED * 2.0) + Vector3.DOWN * DRAG_SPEED
			if _grip <= 0.0:
				_rest = REST
			return
		_let_go()
	var raft := target as RigidBody3D
	var mesh := raft.get_node_or_null(^"VoxelMesh") as MeshInstance3D if raft else null
	if mesh:
		if _hull != raft:
			_let_go()
			_hull = raft
			add_collision_exception_with(raft)
		var box := raft.global_transform * mesh.get_aabb()
		var under := Vector3(box.get_center().x, box.position.y - HANG, box.get_center().z)
		if _slips_off(raft, box):
			_make_for(under + Vector3.DOWN * 1.5) # nothing to hold: it waits below
		elif global_position.distance_to(under) < LATCH:
			raft.sleeping = false
			raft.apply_central_force(Vector3.DOWN * SINK_PULL)
			linear_velocity = (under - global_position) * 8.0 + raft.linear_velocity
		else:
			_make_for(under)
		return
	_let_go()
	if p and _swimming(p) and _rest <= 0.0 and global_position.distance_to(p.global_position) <= BITE_REACH:
		_grip = GRIP_FOR
	elif target:
		_make_for(target.global_position)
	else:
		linear_velocity = _drift()


## Whether a hull is too slick to hold where it would grip, the middle of its underside: the rule that sheds climbers.
func _slips_off(raft: RigidBody3D, box: AABB) -> bool:
	var mid := box.get_center()
	var ray := PhysicsRayQueryParameters3D.create(Vector3(mid.x, box.position.y - 0.5, mid.z), mid, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.get("collider") == raft and Surface.is_slick(Surface.read_hit(city, hit))


## Swims at `to`, never out of the water.
# ponytail: straight at it, so a wall between holds it up; path round if that shows
func _make_for(to: Vector3) -> void:
	to.y = minf(to.y, city.flood.level - 0.4)
	linear_velocity = (to - global_position).limit_length() * SPEED + _drift()
	if Vector2(linear_velocity.x, linear_velocity.z).length() > 0.5:
		rotation.y = atan2(-linear_velocity.x, -linear_velocity.z)


## The nearest it can see of a player in the water or a hull afloat with one on it; with neither, it lurks by the
## nearest player.
func _hunt() -> Node3D:
	if _grip > 0.0:
		return target
	var best: Node3D = null
	var d := INF
	for p in _in_sight():
		var prey: Node3D = p if _swimming(p) else _afloat_under(p)
		var e := global_position.distance_to(p.global_position)
		if prey and e < d:
			d = e
			best = prey
	return best if best else _nearest()


## In the water to the chest: a floating player's `state` flickers between walking and swimming.
func _swimming(p: Player) -> bool:
	return (p.state == Player.SWIM or p.state == Player.WALK) and city.flood.depth_at(p.global_position + Vector3.UP * Player.CHEST) > 0.0


## The piece afloat `p` stands on or hangs from, or null.
func _afloat_under(p: Player) -> RigidBody3D:
	var b := p.floor_collider() as RigidBody3D
	if b == null or city.bodies.fragment_of(b) == null:
		return null
	var mesh := b.get_node_or_null(^"VoxelMesh") as MeshInstance3D
	return b if mesh and (b.global_transform * mesh.get_aabb()).position.y < city.flood.level else null


func _bite(dt: float) -> void:
	if _grip > 0.0:
		super(dt)


func _let_go() -> void:
	if _grip > 0.0:
		_grip = 0.0
		_rest = REST
	if is_instance_valid(_hull):
		remove_collision_exception_with(_hull)
	_hull = null


func _die() -> void:
	_let_go()
	super()
