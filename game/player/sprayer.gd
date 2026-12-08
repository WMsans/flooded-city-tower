class_name Sprayer
extends Node
## Fires terrain pieces from Inventory's pouch as kinematic projectiles that fuse onto static voxel terrain on impact.
## A piece that meets a living climber is spent on it: it is pushed, knocked loose and hurt by the piece's hardness.
## A dead one the pieces pass through.

const COOLDOWN := 0.08
const SPEED := 26.0
const GRAVITY := 14.0
const SPRAY_RADIUS := 0.75
const SELF_GUARD := 1.3
const MAX_LIFE := 2.5
const SPREAD := 0.02
const PUSH := 4.0 ## m/s a piece gives a climber it meets

var player: Player
var _cooldown := 0.0
var _projectiles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _shard_idx := 0


## What a piece of `hardness` does to a climber.
static func damage(hardness: int) -> float:
	if hardness <= 1:
		return 0.0
	return [5.0, 15.0, 30.0][hardness - 2] if hardness < 5 else 60.0


func _ready() -> void:
	player = get_parent() as Player
	_rng.randomize()


func _exit_tree() -> void:
	for proj in _projectiles:
		var node: MeshInstance3D = proj.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_projectiles.clear()


## Consumes one piece from Inventory's selected material and launches a shard projectile along camera aim.
func fire_once() -> bool:
	if player == null or player.city == null or player.camera == null or player.inventory == null or not player.is_inside_tree():
		return false
	var mat := player.inventory.consume_piece()
	if mat < 0:
		return false
	var cam := player.camera
	var origin := cam.global_position
	var aim_basis := cam.global_basis
	var dir := -aim_basis.z
	if SPREAD > 0.0:
		dir = (dir + aim_basis.x * _rng.randf_range(-SPREAD, SPREAD) + aim_basis.y * _rng.randf_range(-SPREAD, SPREAD)).normalized()
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.mesh = player.city.debris.shard_mesh(_shard_idx)
	_shard_idx += 1
	mesh.material_override = player.city.debris.shard_material(mat)
	add_child(mesh)
	mesh.global_position = origin
	_projectiles.append({
		"node": mesh,
		"pos": origin,
		"vel": dir * SPEED,
		"mat": mat,
		"life": 0.0,
	})
	return true


## Advances hold-to-spray cooldown and fires `fire_once()` while `holding` is true.
func step(dt: float, holding: bool) -> bool:
	_cooldown = maxf(_cooldown - dt, 0.0)
	if not holding or _cooldown > 0.0:
		return false
	if fire_once():
		_cooldown = COOLDOWN
		return true
	return false


func _physics_process(dt: float) -> void:
	if _projectiles.is_empty():
		return
	if player == null or player.city == null or not player.is_inside_tree():
		_exit_tree()
		return
	var city := player.city
	var space := player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	var i := _projectiles.size() - 1
	while i >= 0:
		var proj: Dictionary = _projectiles[i]
		var life: float = float(proj.life) + dt
		var pos: Vector3 = proj.pos
		if life >= MAX_LIFE or city.flood.depth_at(pos) > 0.0:
			_remove_projectile(i)
			i -= 1
			continue
		var vel: Vector3 = proj.vel + Vector3.DOWN * GRAVITY * dt
		var next_pos := pos + vel * dt
		var q := PhysicsRayQueryParameters3D.create(pos, next_pos, 1 | 4)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		while not hit.is_empty() and hit.collider is Climber and (hit.collider as Climber).mode == Climber.DEAD:
			exclude.append((hit.collider as Climber).get_rid()) # through the dead
			q.exclude = exclude
			hit = space.intersect_ray(q)
		if not hit.is_empty():
			if hit.collider is Climber:
				var k := hit.collider as Climber
				var d := Borrow.material_def(int(proj.mat))
				k.hurt(damage(d.hardness if d else 0), &"spray")
				k.knock()
				k.linear_velocity += vel.normalized() * PUSH
			elif not (hit.collider is RigidBody3D) and city.flood.depth_at(hit.position) <= 0.0:
				var body_center := player.global_position + Vector3.UP * 0.9
				if hit.position.distance_to(body_center) > SELF_GUARD:
					city.world.build_sphere(hit.position + hit.normal * 0.25, SPRAY_RADIUS, int(proj.mat))
				else:
					player.inventory.add_piece(int(proj.mat), 1)
			_remove_projectile(i)
			i -= 1
			continue
		if city.flood.depth_at(next_pos) > 0.0:
			_remove_projectile(i)
			i -= 1
			continue
		proj.life = life
		proj.pos = next_pos
		proj.vel = vel
		var node: MeshInstance3D = proj.node
		if is_instance_valid(node):
			node.global_position = next_pos
			node.rotate_x(dt * 8.0)
			node.rotate_y(dt * 6.0)
		i -= 1


func _remove_projectile(idx: int) -> void:
	var proj: Dictionary = _projectiles[idx]
	var node: MeshInstance3D = proj.get("node")
	if is_instance_valid(node):
		node.queue_free()
	_projectiles.remove_at(idx)
