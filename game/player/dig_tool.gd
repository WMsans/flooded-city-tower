class_name DigTool
extends Node
## Instant voxel carving tool: digs terrain or loose VoxelFragments with a sphere brush and bursts debris shards.

const COOLDOWN := 0.07
const REACH := 6.0
const BRUSH := 1.2
const DIG_POWER := 5

var player: Player
var _cooldown := 0.0


func _ready() -> void:
	player = get_parent() as Player


## Carves a sphere at the nearer of VoxelWorld terrain or a loose VoxelFragment within REACH, bursting debris on removal.
func dig_once() -> bool:
	if player == null or player.city == null or player.camera == null or not player.is_inside_tree():
		return false
	var city := player.city
	var cam := player.camera
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var terrain := city.world.raycast(from, dir, REACH)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH, 1)
	q.exclude = [player.get_rid()]
	var phys := player.get_world_3d().direct_space_state.intersect_ray(q)

	var frag: VoxelFragment = null
	var hit_pos := Vector3.ZERO
	var hit_normal := Vector3.ZERO
	if not phys.is_empty() and phys.collider is RigidBody3D:
		var part := city.bonds.part_from_hit(phys.collider, phys.shape)
		var candidate := city.bridge.fragment_of(part) as VoxelFragment if part else null
		if terrain.is_empty() or from.distance_to(phys.position) < from.distance_to(terrain.position):
			if candidate == null:
				return false
			frag = candidate
			hit_pos = phys.position
			hit_normal = phys.normal

	if frag == null:
		if terrain.is_empty():
			return false
		hit_pos = terrain.position
		hit_normal = terrain.normal

	var dig_at := hit_pos - hit_normal * (BRUSH * 0.3)
	var result: Dictionary = frag.dig_sphere(dig_at, BRUSH, DIG_POWER) if frag else city.world.dig_sphere(dig_at, BRUSH, DIG_POWER)
	if float(result.get("volume", 0.0)) > 0.0:
		city.debris.burst(result, hit_pos, 3.5, BRUSH)
		return true
	return false


## Advances hold-to-dig cooldown and fires `dig_once()` while `holding` is true.
func step(dt: float, holding: bool) -> bool:
	_cooldown = maxf(_cooldown - dt, 0.0)
	if not holding or _cooldown > 0.0:
		return false
	_cooldown = COOLDOWN
	return dig_once()
