class_name WindCone
extends Node3D
## Wind along this node's -Z: a cone that pushes bodies by their face against their weight (foam flies, timber
## drifts, steel stays), dries what it blows over, carries `carry` (a spray, cold, ...) down its length, fans fire
## downwind, and raises dust off rubble. As a weather front (`gust`) it is city-wide: it pushes and fans in a box round
## every player, and leaves the rest alone.

const EVERY := 0.1 ## seconds between its work on the voxels
const MOUTH := 1.0 ## metres: the cone's least half-width, at its mouth
const AIR := {"wetness": 0.0, "temperature": 20.0}
const DUSTY: Array[int] = [Mat.RUBBLE, Mat.SAND, Mat.BROKEN_CONCRETE, Mat.CHAR]
const SHELTER := 12.0 ## metres upwind a solid body shelters a body from the push
const SHELTER_KEEP := 0.05 ## of the push a sheltered body still feels

@export var strength := 1500.0 ## N on each square metre of a body's face, at the mouth: a 1 m foam block (88 kg) flies, timber barely drifts
@export var length := 8.0
@export var angle := 20.0 ## half-angle, degrees

var blowing := false
var force_scale := 1.0 ## times its push: a front's gust and dusk ramp
var gust := Callable() ## set: a front, blowing in a box `length` a side round every player at gust.call(height) of its strength
@export var carry := {} ## element values the wind carries with it

var _clock := 0.0
var _bodies: Array = [] ## [body, face m2], what the cone covers, refreshed with the voxels
var _ball := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func _physics_process(dt: float) -> void:
	if not blowing:
		return
	var city := get_tree().get_first_node_in_group(&"city") as CityWorld
	if city == null:
		return
	_clock -= dt
	if _clock <= 0.0:
		_clock = EVERY
		if gust.is_valid():
			_gather(city)
			_fan(city)
		else:
			_find_bodies(city)
			_blow_voxels(city)
	var dir := -global_basis.z.normalized()
	for e: Array in _bodies:
		if not is_instance_valid(e[0]):
			continue
		var b: Node3D = e[0]
		var push: Vector3 = dir * strength * force_scale * e[1] * _falloff(b.global_position)
		var at: Vector3 = b.global_position + (Vector3.UP * Player.CHEST if b is Player else Vector3.ZERO)
		if sheltered(city, at, dir):
			push *= SHELTER_KEEP
		if b is Player:
			var p := b as Player
			var scale := p.sprayer.stat(Stats.WIND_PUSH, 1.0) if p.sprayer != null else 1.0
			p.push(push / 80.0 * scale)
		elif b is RigidBody3D and not (b as RigidBody3D).freeze:
			(b as RigidBody3D).sleeping = false
			(b as RigidBody3D).apply_central_force(push)


## Whether solid terrain within SHELTER metres upwind of `at` along `-dir` shelters a body there.
static func sheltered(city: CityWorld, at: Vector3, dir: Vector3) -> bool:
	return city != null and dir.length_squared() > 0.0 and not city.world.raycast(at, -dir, SHELTER).is_empty()


func _falloff(p: Vector3) -> float:
	if gust.is_valid():
		return gust.call(p.y)
	return clampf(1.0 - global_position.distance_to(p) / length, 0.0, 1.0)


## Inside the cone: along it within `reach`, and no further off its line than its width there (at least MOUTH).
func _in_cone(p: Vector3, reach: float) -> bool:
	var dir := -global_basis.z.normalized()
	var to := p - global_position
	var along := to.dot(dir)
	return along > 0.0 and along < reach and (to - dir * along).length() <= maxf(MOUTH, along * tan(deg_to_rad(angle)))


func _find_bodies(city: CityWorld) -> void:
	_bodies.clear()
	_ball.radius = length * 0.5
	_query.shape = _ball
	_query.transform = Transform3D(Basis(), global_position - global_basis.z.normalized() * length * 0.5)
	_query.collision_mask = 1 | 2 | 4
	var seen := {}
	for hit in Geyser.rigid_hits(get_world_3d().direct_space_state, _query, true):
		var b: Node3D = hit.collider
		if seen.has(b) or not _in_cone(b.global_position, length):
			continue
		seen[b] = true
		_bodies.append([b, _face(city, b)])


## A front's bodies: players and pieces within half of `length` of a player.
func _gather(city: CityWorld) -> void:
	_bodies.clear()
	var players := get_tree().get_nodes_in_group(&"player")
	for b: Node3D in players + city.bodies.all():
		if players.any(func(p: Node3D) -> bool: return _boxed(p.global_position, b.global_position)):
			_bodies.append([b, _face(city, b)])


func _boxed(centre: Vector3, p: Vector3) -> bool:
	var d := (p - centre).abs()
	return maxf(d.x, maxf(d.y, d.z)) <= length * 0.5


## A front's fire: what burns near a player leaps downwind, further the harder it blows.
func _fan(city: CityWorld) -> void:
	var reach := maxf(force_scale, 0.2)
	for p: Node3D in get_tree().get_nodes_in_group(&"player"):
		var box := AABB(p.global_position - Vector3.ONE * length * 0.5, Vector3.ONE * length)
		for at: Vector3 in city.world.get_burning_points(box, 32):
			_leap(city.world, at, reach)


## Fire at `p` carried downwind, as far as `reach` times a leap.
func _leap(world: VoxelWorld, p: Vector3, reach := 1.0) -> void:
	var dir := -global_basis.z.normalized()
	for d in [0.6, 1.2, 2.0]:
		world.add_element_sphere(p + dir * d * reach, 0.35, {"temperature": 450.0, "fire_strength": 1.0}, EVERY * 1.2)


## A body's face to the wind, square metres: a piece's from its voxels, anything else's from its shape.
func _face(city: CityWorld, b: Node3D) -> float:
	var f := city.bodies.fragment_of(b as RigidBody3D) if b is RigidBody3D else null
	if f:
		return pow(f.get_volume(), 2.0 / 3.0)
	if b is CharacterBody3D:
		return 0.7
	var box := AABB()
	for o in (b as CollisionObject3D).get_shape_owners():
		for i in (b as CollisionObject3D).shape_owner_get_shape_count(o):
			box = box.merge((b as CollisionObject3D).shape_owner_get_shape(o, i).get_debug_mesh().get_aabb())
	return maxf(box.size.x * box.size.y, 0.05)


func _blow_voxels(city: CityWorld) -> void:
	var dir := -global_basis.z.normalized()
	var cold := float(carry.get("temperature", 20.0)) < 0.0
	var reach := length * (1.5 if cold else 1.0) # cold carries further on the wind
	var world := city.world
	var mat_set := world.material_set
	var span := int(reach)
	var oil_srcs: Array = [] ## [[pos, dist_along_cone]]
	var max_burn_along := -1.0
	for i in range(1, span + 1):
		var at := global_position + dir * float(i)
		var r := maxf(MOUTH, float(i) * tan(deg_to_rad(angle)))
		world.add_element_sphere(at - Vector3.UP * 0.8, r, carry if not carry.is_empty() else AIR, EVERY * 1.2,
			4.0 if not carry.is_empty() else 0.2) # with nothing to carry, it dries, and cools what is hot
		var ground := world.raycast(at + Vector3.UP * 0.5, Vector3.DOWN, 3.5, true)
		if not ground.is_empty():
			var in_liq := world.is_in_liquid(ground.position)
			if not in_liq and DUSTY.has(ground.material):
				Haze.add(ground.position + Vector3.UP * 1.0, 1.6, 3.0)
			var inside: Vector3 = ground.position if in_liq else ground.position - ground.normal * 0.25
			var ch := world.get_chemistry(inside)
			var def: VoxelMaterialDef = mat_set.materials[ground.material] if (mat_set != null and ground.material >= 0 and ground.material < mat_set.materials.size()) else null
			var is_oily := def != null and def.chem_oily
			if (is_oily or ch.get("oil", 0.0) > 0.3) and ch.get("frost", 0.0) <= 0.3:
				oil_srcs.append([inside, float(i)])
			if ch.get("burning", false) or float(ch.get("temperature", 20.0)) >= 250.0:
				max_burn_along = maxf(max_burn_along, float(i))
	var box := AABB(global_position, Vector3.ZERO).expand(global_position + dir * reach).grow(reach * tan(deg_to_rad(angle)) + 1.0)
	var burning := world.get_burning_points(box, 256)
	for p: Vector3 in burning: # the fire leaps downwind
		if _in_cone(p, reach):
			_leap(world, p)
			max_burn_along = maxf(max_burn_along, (p - global_position).dot(dir))
	if max_burn_along > 0.0:
		for s: Array in oil_srcs:
			if max_burn_along > float(s[1]): # fuel vapour carries a spark back upwind along the cone
				world.add_element_sphere(s[0] as Vector3, 0.8, {"temperature": 500.0, "fire_strength": 1.0}, 0.3, 12.0)
