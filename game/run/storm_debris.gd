class_name StormDebris
extends Node
## Falling wreckage during Storm Debris nights: a dark shadow marks each landing spot for TELEGRAPH seconds, then a
## fast piece falls and hits the roof (or players in the open) around the players.

signal impacted(at: Vector3)

const TELEGRAPH := 1.2 ## seconds the shadow warns before the piece falls
const HIT := 30.0 ## HP of a direct hit at full body strength
const PER_SQUALL_SECOND := 1.5 ## pieces per second round each player in a squall
const PER_LULL_SECOND := 0.1 ## pieces per second round each player in a lull
const SPREAD := 20.0 ## metres round each player pieces land within
const KNOCKBACK := 8.0 ## m/s a hit throws a player
const IMPACT_REACH := 1.2 ## metres from the impact a player is hit
const BALL := 1.0 ## metres of voxels a piece hits
const INSET := 0.25 ## metres under the landing point the ball is centred, so a 1 m roof is breached
const DIG_POWER := 2 ## smashes hardness 1-2
const HARD_POWER := 4 ## digs hardness 3-4 when they crack or breach
const FALL_HEIGHT := 20.0 ## metres a piece falls from once its telegraph ends
const FALL_SPEED := 45.0 ## m/s, fast and kinematic
const BODY_HEIGHT := 1.8 ## player capsule height, for distance to the impact
const MAX_TRIES := 16 ## tries to find a sky-facing surface round a player

var city: CityWorld
var clock: RunClock
var weather: Weather ## supplies body_strength_at; none means full strength

var _hits := {} ## Vector3i 1 m cell -> hits on hardness 3-4 there
var _pieces: Array[Dictionary] = [] ## pieces in telegraph or falling
var _acc := {} ## player instance id -> pieces owed
var _ray := PhysicsRayQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	if city:
		_rng.seed = hash(["debris", city.run_seed])


## Forces a piece to land at the sky-facing point `at` after its telegraph.
func drop(at: Vector3, normal := Vector3.UP) -> void:
	var shadow := _make_shadow(at, normal)
	_pieces.append({"at": at, "normal": normal.normalized(), "left": TELEGRAPH, "shadow": shadow, "mesh": null, "dist": 0.0})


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
			continue
		piece.dist = float(piece.dist) - FALL_SPEED * dt
		var mesh: MeshInstance3D = piece.mesh
		if is_instance_valid(mesh):
			mesh.global_position = piece.at + piece.normal * maxf(float(piece.dist), 0.0)
		if float(piece.dist) <= 0.0:
			if is_instance_valid(mesh):
				mesh.queue_free()
			_pieces.remove_at(i)
			_impact(piece.at, piece.normal)


func _spawn_tick(dt: float) -> void:
	if weather == null or not weather.active() or not is_instance_valid(city):
		_acc.clear()
		return
	var rate := PER_SQUALL_SECOND if weather.squall() == &"squall" else PER_LULL_SECOND
	var seen := {}
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or (p.city != null and p.city != city):
			continue
		var id := p.get_instance_id()
		seen[id] = true
		var due := float(_acc.get(id, 0.0)) + rate * weather.ramp() * dt
		while due >= 1.0:
			due -= 1.0
			_spawn_round(p)
		_acc[id] = due
	for id in _acc.keys():
		if not seen.has(id):
			_acc.erase(id)


func _spawn_round(p: Player) -> void:
	for attempt in MAX_TRIES:
		var angle := _rng.randf() * TAU
		var reach := sqrt(_rng.randf()) * SPREAD
		var x := p.global_position.x + cos(angle) * reach
		var z := p.global_position.z + sin(angle) * reach
		var top := p.global_position.y + 60.0
		var bottom := maxf(city.flood.level, p.global_position.y - 120.0)
		var hit := _surface_at(Vector3(x, top, z), bottom)
		if hit.is_empty():
			continue
		if hit.normal.y < 0.5 or hit.position.y < city.flood.level:
			continue
		drop(hit.position, hit.normal)
		return


## The first thing straight down from `from` to `bottom`: a raft or part by physics, the city by its voxels.
func _surface_at(from: Vector3, bottom: float) -> Dictionary:
	var to := Vector3(from.x, bottom, from.z)
	_ray.from = from
	_ray.to = to
	var hit := city.get_world_3d().direct_space_state.intersect_ray(_ray)
	var ground: Dictionary = city.world.raycast(from, Vector3.DOWN, from.y - bottom)
	if not ground.is_empty() and (hit.is_empty() or ground.position.y > hit.position.y):
		ground.collider = city.world
		return ground
	return hit


func _begin_fall(piece: Dictionary) -> void:
	var shadow: Node = piece.shadow
	if is_instance_valid(shadow):
		shadow.queue_free()
	var mesh := MeshInstance3D.new()
	mesh.name = &"DebrisPiece"
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.5, 0.6)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.22, 0.2, 0.18)
	box.material = look
	mesh.mesh = box
	add_child(mesh)
	mesh.global_position = piece.at + piece.normal * FALL_HEIGHT
	piece.mesh = mesh
	piece.dist = FALL_HEIGHT


func _make_shadow(at: Vector3, normal: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = &"DebrisShadow"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.04
	disc.radial_segments = 16
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.0, 0.0, 0.0, 0.55)
	disc.material = look
	m.mesh = disc
	add_child(m)
	m.global_position = at + normal * 0.03
	return m


func _impact(at: Vector3, normal: Vector3) -> void:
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
	_hit_players(at)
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


func _hit_players(at: Vector3) -> void:
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD or (p.city != null and p.city != city):
			continue
		if _body_distance(p, at) > IMPACT_REACH or _shielded(p, at):
			continue
		var strength := weather.body_strength_at(p.global_position.y) if weather != null else 1.0
		p.hurt(HIT * strength)
		if p.state == Player.DEAD:
			continue
		if p.state == Player.CLIMB:
			p.state = Player.WALK
			p.peak_y = p.global_position.y
		var away := Vector3(p.global_position.x - at.x, 0.0, p.global_position.z - at.z)
		if away.length_squared() < 0.0001:
			away = Vector3.FORWARD
		p.velocity += away.normalized() * KNOCKBACK


## Distance from `at` to the player's vertical capsule segment.
func _body_distance(p: Player, at: Vector3) -> float:
	var feet := p.global_position
	var closest_y := clampf(at.y, feet.y, feet.y + BODY_HEIGHT)
	return Vector3(feet.x, closest_y, feet.z).distance_to(at)


## Whether a solid roof sits between the impact above and the player's head.
func _shielded(p: Player, at: Vector3) -> bool:
	var head := p.global_position + Vector3.UP * BODY_HEIGHT
	if at.y <= head.y:
		return false
	var diff := at - head
	return not city.world.raycast(head, diff.normalized(), diff.length() - 0.05).is_empty()
