class_name StormDebris
extends Node3D
## Falling wreckage during Tempest nights: a dark shadow marks each landing spot for TELEGRAPH seconds, then a
## fast piece streaks in along the wind vector and hits roofs, windward walls, or exposed players.

signal impacted(at: Vector3)

const TELEGRAPH := 1.2 ## seconds the shadow warns before the piece falls
const HIT := 30.0 ## HP of a direct hit at full intensity
const PER_SQUALL_SECOND := 2.2 ## pieces per second round each player in a squall
const PER_LULL_SECOND := 0.15 ## pieces per second round each player in a lull
const NEAR_SPREAD := 6.0 ## metres round each player 50% of squall pieces target
const FAR_SPREAD := 18.0 ## metres round each player outer scatter pieces reach
const KNOCKBACK := 12.0 ## m/s a hit throws a player downwind
const IMPACT_REACH := 1.5 ## metres from the impact a player is hit
const BALL := 1.15 ## metres of voxels a piece hits
const INSET := 0.25 ## metres under the landing point the ball is centred, so a 1 m roof or wall is breached
const DIG_POWER := 2 ## smashes hardness 1-2
const HARD_POWER := 4 ## digs hardness 3-4 when they crack or breach
const FALL_HEIGHT := 45.0 ## metres back along -fall_dir a piece streaks from once its telegraph ends
const FALL_SPEED := 55.0 ## m/s, fast and kinematic
const BODY_HEIGHT := 1.8 ## player capsule height, for distance to the impact
const MAX_TRIES := 16 ## tries to find a wind-facing surface round a player

var city: CityWorld
var clock: RunClock
var weather: Weather ## supplies intensity() and heading; none means full strength, straight down

var _hits := {} ## Vector3i 1 m cell -> hits on hardness 3-4 there
var _pieces: Array[Dictionary] = [] ## pieces in telegraph or falling
var _acc := {} ## player instance id -> pieces owed
var _ray := PhysicsRayQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()
var _visual_rng := RandomNumberGenerator.new()


func _ready() -> void:
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	if city:
		_rng.seed = hash(["debris", city.run_seed])
		_visual_rng.seed = hash(["debris_visual", city.run_seed])


## Forces a piece to land at `at` (striking along `dir`) after its telegraph.
func drop(at: Vector3, normal := Vector3.UP, dir := Vector3.DOWN) -> void:
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.DOWN
	var shadow := _make_shadow(at, n)
	_pieces.append({"at": at, "normal": n, "dir": d, "left": TELEGRAPH, "shadow": shadow, "mesh": null, "dist": 0.0})


func _physics_process(dt: float) -> void:
	if city == null:
		return
	_spawn_tick(dt)
	for i in range(_pieces.size() - 1, -1, -1):
		var piece: Dictionary = _pieces[i]
		if piece.mesh == null:
			piece.left = float(piece.left) - dt
			if float(piece.left) <= 0.0:
				_begin_fall(piece)
			else:
				var shadow: MeshInstance3D = piece.shadow
				if is_instance_valid(shadow):
					DebrisVfx.update_telegraph_ring(shadow,
						1.0 - clampf(float(piece.left) / TELEGRAPH, 0.0, 1.0), _flood_level())
			continue
		piece.dist = float(piece.dist) - FALL_SPEED * dt
		var mesh: MeshInstance3D = piece.mesh
		var fall_dir: Vector3 = piece.dir
		if is_instance_valid(mesh):
			mesh.global_position = piece.at - fall_dir * maxf(float(piece.dist), 0.0)
			mesh.rotate_object_local(piece.spin_axis, float(piece.spin_speed) * dt)
		if float(piece.dist) <= 0.0:
			if is_instance_valid(mesh):
				mesh.queue_free()
			_pieces.remove_at(i)
			_impact(piece.at, piece.normal, fall_dir)


func _spawn_tick(dt: float) -> void:
	if weather == null or not weather.active() or not is_instance_valid(city):
		_acc.clear()
		return
	var rate := PER_SQUALL_SECOND if weather.squall() == &"squall" else PER_LULL_SECOND
	var power := weather.intensity()
	var seen := {}
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or (p.city != null and p.city != city):
			continue
		var id := p.get_instance_id()
		seen[id] = true
		var due := float(_acc.get(id, 0.0)) + rate * power * dt
		while due >= 1.0:
			due -= 1.0
			_spawn_round(p)
		_acc[id] = due
	for id in _acc.keys():
		if not seen.has(id):
			_acc.erase(id)


## Angled fall vector slanted along the Tempest wind heading (~35 deg from vertical).
func _fall_dir() -> Vector3:
	var w := Vector3(weather.heading.x, 0.0, weather.heading.z) if weather != null else Vector3.ZERO
	if w.length_squared() > 1e-6:
		w = w.normalized()
	return (Vector3.DOWN * 1.4 + w).normalized()


func _spawn_round(p: Player) -> void:
	var dir := _fall_dir()
	var in_squall := weather != null and weather.squall() == &"squall"
	for attempt in MAX_TRIES:
		var angle := _rng.randf() * TAU
		var reach: float
		if in_squall and _rng.randf() < 0.5:
			reach = sqrt(_rng.randf()) * NEAR_SPREAD
		elif in_squall:
			reach = lerpf(NEAR_SPREAD, FAR_SPREAD, _rng.randf())
		else:
			reach = sqrt(_rng.randf()) * FAR_SPREAD
		var ref := Vector3(p.global_position.x + cos(angle) * reach, p.global_position.y, p.global_position.z + sin(angle) * reach)
		var start := ref - dir * FALL_HEIGHT
		var end := ref + dir * 25.0
		var hit := _surface_along(start, end)
		if hit.is_empty():
			continue
		if hit.position.y < city.flood.level or hit.normal.dot(-dir) < 0.15:
			continue
		drop(hit.position, hit.normal, dir)
		return


## The first surface along the ray from `from` to `to`: a raft or part by physics, the city by its voxels.
func _surface_along(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	var hit := city.get_world_3d().direct_space_state.intersect_ray(_ray)
	var diff := to - from
	var dist := diff.length()
	if dist <= 1e-4:
		return hit
	var ground: Dictionary = city.world.raycast(from, diff / dist, dist)
	if not ground.is_empty() and (hit.is_empty() or from.distance_squared_to(ground.position) < from.distance_squared_to(hit.position)):
		ground.collider = city.world
		return ground
	return hit


func _begin_fall(piece: Dictionary) -> void:
	var shadow: Node = piece.shadow
	if is_instance_valid(shadow):
		shadow.queue_free()
	var mesh := DebrisVfx.make_debris_chunk(_visual_rng)
	var tail := mesh.get_node_or_null(^"MotionTail") as MeshInstance3D
	if tail != null:
		var tail_mat := tail.material_override as ShaderMaterial
		if tail_mat != null:
			tail_mat.set_shader_parameter(&"flood_y", _flood_level())
	add_child(mesh)
	var fall_dir: Vector3 = piece.dir
	mesh.global_position = piece.at - fall_dir * FALL_HEIGHT
	mesh.reset_physics_interpolation()
	var spin := Vector3(_visual_rng.randf_range(-1.0, 1.0), _visual_rng.randf_range(-1.0, 1.0), _visual_rng.randf_range(-1.0, 1.0))
	piece.spin_axis = spin.normalized() if spin.length_squared() > 0.001 else Vector3.RIGHT
	piece.spin_speed = _visual_rng.randf_range(3.5, 8.5)
	piece.mesh = mesh
	piece.dist = FALL_HEIGHT


func _flood_level() -> float:
	return city.flood.level if city != null and city.flood != null else 0.0


func _make_shadow(at: Vector3, normal: Vector3) -> MeshInstance3D:
	var m := DebrisVfx.make_telegraph_ring(_flood_level())
	add_child(m)
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	DebrisVfx.orient_to_normal(m, n)
	m.global_position = at + n * 0.04
	m.reset_physics_interpolation()
	return m


func _impact(at: Vector3, normal: Vector3, dir: Vector3) -> void:
	var material := _material_at(at, normal)
	var hardness := _hardness(material)
	var core := at - normal * INSET
	city.world.dig_sphere(core, BALL, DIG_POWER)
	if hardness >= 3 and hardness <= 4:
		var cell := Vector3i(floori(at.x), floori(at.y), floori(at.z))
		var hits := int(_hits.get(cell, 0)) + 1
		_hits[cell] = hits
		if hits == 2:
			city.world.dig_sphere(core, BALL, HARD_POWER)
			city.world.build_sphere(core, BALL, Mat.BROKEN_CONCRETE)
		elif hits >= 3:
			city.world.dig_sphere(core, BALL, HARD_POWER)
	if DisplayServer.get_name() != "headless":
		DebrisVfx.spawn_impact_burst(self, at, normal)
	CameraFeel.shake_at(get_tree(), at, 24.0, 0.38, 0.025, &"storm_debris")
	_hit_players(at, dir)
	impacted.emit(at)


func _material_at(at: Vector3, normal: Vector3) -> int:
	var hit := city.world.raycast(at + normal * 2.0, -normal, 3.5)
	if not hit.is_empty():
		return int(hit.get("material", -1))
	return int(Surface.read(city, null, -1, at).material)


func _hardness(material: int) -> int:
	var set_ := city.world.material_set if city and city.world else null
	if set_ == null or material < 0 or material >= set_.materials.size():
		return 0
	var def: VoxelMaterialDef = set_.materials[material]
	return def.hardness if def else 0


func _hit_players(at: Vector3, dir: Vector3) -> void:
	var wind_flat := Vector3(dir.x, 0.0, dir.z)
	if wind_flat.length_squared() > 1e-6:
		wind_flat = wind_flat.normalized()
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD or (p.city != null and p.city != city):
			continue
		if _body_distance(p, at) > IMPACT_REACH or _shielded(p, at, dir):
			continue
		var strength := weather.intensity() if weather != null else 1.0
		p.hurt(HIT * strength, Wounds.BRUISE)
		if p.state == Player.DEAD:
			continue
		var away := Vector3(p.global_position.x - at.x, 0.0, p.global_position.z - at.z)
		if away.length_squared() < 0.0001:
			away = wind_flat if wind_flat.length_squared() > 1e-6 else Vector3.FORWARD
		else:
			away = away.normalized()
		if wind_flat.length_squared() > 1e-6:
			away = (away + wind_flat).normalized()
		p.release_climb()
		p.velocity += away * KNOCKBACK
		if p.is_local and p.camera_feel != null:
			p.camera_feel.add_trauma(0.45, &"storm_debris_hit", 0.95)
			if p.camera != null:
				var local_away := p.camera.global_basis.inverse() * away
				p.camera_feel.add_kick(local_away * 1.4, Vector3.ZERO, 0.0, local_away * 0.03, Vector3(deg_to_rad(-1.5), 0.0, 0.0))


## Distance from `at` to the player's vertical capsule segment.
func _body_distance(p: Player, at: Vector3) -> float:
	var feet := p.global_position
	var closest_y := clampf(at.y, feet.y, feet.y + BODY_HEIGHT)
	return Vector3(feet.x, closest_y, feet.z).distance_to(at)


## Whether solid terrain shields the player from an angled impact at `at` arriving along `dir`.
func _shielded(p: Player, at: Vector3, dir: Vector3) -> bool:
	var chest := p.global_position + Vector3.UP * 1.2
	var diff := at - chest
	var dist := diff.length()
	if dist > 0.15 and not city.world.raycast(chest, diff / dist, dist - 0.05).is_empty():
		return true
	if diff.dot(dir) > 0.0 and not city.world.raycast(chest, -dir, 1.5).is_empty():
		return true
	return false
