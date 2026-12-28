class_name Flotsam
extends Node3D
## A steady field of large buoyant chunks floating on open water around active players: enough salvage to find and
## siphon for raft hulls without matching Raft's density. Pieces left out of range or harvested are replaced up to
## the target count, within TerrainDebris's global piece budget; nothing is evicted to make room.

const TARGET_PER_PLAYER := 32 ## floating chunks kept around each active player
const MAX_TOTAL := 64 ## overall cap with several players
const RANGE := 64.0 ## metres from a player a chunk may lie within
const NEAR := 10.0 ## metres clear of a player chunks spawn outside
const CULL_RANGE := 110.0 ## metres from every player past which a tracked chunk is freed
const INITIAL_DELAY := 0.5 ## seconds after a player becomes active before the first batch appears
const INTERVAL := 0.4 ## seconds between replenishment batches
const BATCH := 8 ## chunks added at most per batch
const SPACING := 3.0 ## metres between chunk centres
const CLEARANCE := 1.0 ## metres around a chunk's centre checked clear of terrain at the waterline
const MATS: Array[int] = [Mat.FOAM, Mat.TIMBER]
const QUERY_RADIUS := 1.15 ## physics clearance sphere for a spawning chunk

@export var city: CityWorld

var _rng := RandomNumberGenerator.new()
var _pieces: Array[RigidBody3D] = [] ## field chunks only; start/dawn/manual debris are not evicted or counted here
var _timer := INITIAL_DELAY
var _spawned := 0
var _ball := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	_ball.radius = QUERY_RADIUS
	_query.shape = _ball
	_query.collision_mask = 1 | 2 | 4 | TerrainDebris.DEBRIS_LAYER
	_rng.seed = hash(["flotsam_field", city.run_seed if city else 0])


func _physics_process(dt: float) -> void:
	if city == null or city.flood == null or city.debris == null:
		return
	_prune()
	var players := _active_players()
	if players.is_empty():
		return
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = INTERVAL
	_cull_far(players)
	var wanted := mini(MAX_TOTAL, TARGET_PER_PLAYER * players.size())
	var missing := wanted - _pieces.size()
	if missing <= 0:
		return
	for _i in mini(missing, BATCH):
		if city.debris.piece_count() >= TerrainDebris.MAX_PIECES:
			break
		if not _spawn_one(players):
			break


func _active_players() -> Array[Player]:
	var out: Array[Player] = []
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p != null and p.active and p.state != Player.DEAD and (p.city == null or p.city == city):
			out.append(p)
	return out


func _spawn_one(players: Array[Player]) -> bool:
	for _try in 32:
		var p: Player = players[_rng.randi() % players.size()]
		var angle := _rng.randf() * TAU
		var dist := lerpf(NEAR, RANGE, sqrt(_rng.randf()))
		var level := city.flood.level
		var at := Vector3(p.global_position.x + cos(angle) * dist, level + 0.35, p.global_position.z + sin(angle) * dist)
		if not _clear(at):
			continue
		var mat := MATS[_spawned % MATS.size()]
		var piece := city.debris.spawn_floating(at, mat)
		if piece != null:
			_spawned += 1
			_pieces.append(piece)
			return true
	return false


## Open water, with room for the whole chunk: not solid terrain at the surface, clear of loaded collision and
## spaced from the other field chunks.
func _clear(at: Vector3) -> bool:
	var level := city.flood.level
	for off: Vector3 in [Vector3.ZERO, Vector3(CLEARANCE, 0.0, 0.0), Vector3(-CLEARANCE, 0.0, 0.0),
			Vector3(0.0, 0.0, CLEARANCE), Vector3(0.0, 0.0, -CLEARANCE)]:
		var probe := Vector3(at.x + off.x, level + 0.3, at.z + off.z)
		if city.generator.is_solid(probe) or city.world.get_density(probe) > 0.0:
			return false
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space != null:
		_query.transform = Transform3D(Basis(), at)
		if not space.intersect_shape(_query, 1).is_empty():
			return false
	for piece in _pieces:
		if is_instance_valid(piece) and Vector2(piece.global_position.x - at.x, piece.global_position.z - at.z).length() < SPACING:
			return false
	return true


func _prune() -> void:
	var write := 0
	for i in _pieces.size():
		var piece := _pieces[i]
		if is_instance_valid(piece) and not piece.is_queued_for_deletion():
			_pieces[write] = piece
			write += 1
	_pieces.resize(write)


func _cull_far(players: Array[Player]) -> void:
	var keep: Array[RigidBody3D] = []
	for piece in _pieces:
		if not is_instance_valid(piece) or piece.is_queued_for_deletion():
			continue
		var far := true
		for p: Player in players:
			if Vector2(piece.global_position.x - p.global_position.x,
					piece.global_position.z - p.global_position.z).length() <= CULL_RANGE:
				far = false
				break
		if far:
			piece.queue_free()
		else:
			keep.append(piece)
	_pieces = keep
