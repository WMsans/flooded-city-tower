class_name ToyProp
extends RigidBody3D
## Shared base for the non-voxelized low-poly physics toys. Supports physical pushing, Zelda-style carry/drop,
## flood buoyancy/sinking, terrain-ready freeze guarding, sprayer shot reactions, and Layer-5 SiphonArea scoops.

const BODY_LAYER := 4 ## Layer 3, bit 4: loose physics toys
const BODY_MASK := 15 ## Layers 1|2|3|4 (1|2|4|8): terrain, player, toys, debris
const SIPHON_LAYER := 16 ## Layer 5, bit 16: queried only by SiphonSprayer.siphon_once()
const HAZARD_HIT_LAYER := 32 ## Layer 6, bit 32: anchored WorldHazard targets
const READY_EVERY := 0.2 ## seconds between terrain-ready collision polls
const ENCASED_PROBE_EVERY := 0.25 ## seconds between 4 Hz voxel-air breach checks while encased
const ENCASED_PROBE_CENTER := Vector3(0.0, 0.4, 0.0)
const ENCASED_PROBE_OFFSETS: Array[Vector3] = [
	Vector3.ZERO,
	Vector3(0.65, 0.0, 0.0),
	Vector3(-0.65, 0.0, 0.0),
	Vector3(0.0, 0.65, 0.0),
	Vector3(0.0, -0.65, 0.0),
	Vector3(0.0, 0.0, 0.65),
	Vector3(0.0, 0.0, -0.65),
]
const HOLD_REACH := 3.2 ## m from carry target before auto-releasing a snagged toy
const HOLD_WALL_MARGIN := 0.45 ## m kept clear between a wall hit and the held toy
const HOLD_GAIN := 14.0 ## spring gain driving held toy velocity toward target
const HOLD_MAX_SPEED := 18.0 ## m/s max follow speed while held
const DEFAULT_LINEAR_DAMP := 0.35
const DEFAULT_ANGULAR_DAMP := 1.2
const HOLD_LINEAR_DAMP := 8.0
const HOLD_ANGULAR_DAMP := 10.0
const SINK_DESPAWN_DEPTH := 8.0
const OIL_IGNITION := 0.2 ## matches dk_voxel chem::OIL_IGNITION
const OIL_THICK := 0.5 ## matches dk_voxel chem::OIL_THICK
const OIL_FROST_GEL := 0.3 ## matches dk_voxel chem::OIL_FROST_GEL
const OIL_FUSE := 0.4 ## matches dk_voxel chem::OIL_FUSE
const OIL_BLAST_THIN := 2.5 ## matches dk_voxel chem::OIL_BLAST_THIN
const OIL_BLAST_THICK := 4.0 ## matches dk_voxel chem::OIL_BLAST_THICK
const OIL_POWER_THIN := 3 ## matches dk_voxel chem::OIL_POWER_THIN
const OIL_POWER_THICK := 4 ## matches dk_voxel chem::OIL_POWER_THICK
const OIL_BLAST_HEAT := 800.0 ## matches VoxelWorld oil blast heat

@export var max_scoops := 3
@export var scoop_amount := 16
@export var toy_mass := 15.0
@export var buoyant := false
@export var float_height := 0.35
@export var carry_offset := Vector3(0.0, -0.25, -1.65)
@export var upright_torque := 0.0
@export var sink_despawn_depth := SINK_DESPAWN_DEPTH
@export var carryable := true
@export var magnetic := false

var city: CityWorld
var approach := Vector3.FORWARD
var proxy_mode := false
var scoops_left := 3
var depleted := false
var encased := false:
	set(v):
		if encased == v:
			return
		encased = v
		if is_inside_tree():
			if encased:
				freeze = true
			_apply_mode() # VFX stop while buried and wake the moment the crust is breached.

@onready var visual_root: Node3D = get_node_or_null(^"Visual") as Node3D
@onready var siphon_area: Area3D = get_node_or_null(^"SiphonArea") as Area3D
@onready var vfx_root: Node3D = get_node_or_null(^"Vfx") as Node3D

var _cel_done := false
var _holder: Player = null
var _ready_clock := 0.0
var _encased_clock := 0.0
var _terrain_ready := false
var _prev_speed := 0.0
var _weather: Weather
var _physics_mat: PhysicsMaterial


func _ready() -> void:
	_apply_mode()


## Binds this toy to a city run and its approach direction. Call before or after adding to the tree.
func setup(p_city: CityWorld, p_approach: Vector3, p_proxy := false) -> void:
	city = p_city
	approach = p_approach
	proxy_mode = p_proxy
	scoops_left = max_scoops
	if is_inside_tree():
		_apply_mode()


func has_unlimited_scoops() -> bool:
	return max_scoops < 0


func can_siphon() -> bool:
	return not proxy_mode and not depleted and (has_unlimited_scoops() or scoops_left > 0) and is_instance_valid(city)


## Takes one scoop of this toy's payload for the sprayer tank. Empty when it cannot give one.
func siphon_scoop() -> Dictionary:
	if not can_siphon():
		return {}
	var payload := _siphon_payload()
	if not has_unlimited_scoops():
		scoops_left -= 1
	_on_scooped()
	if not has_unlimited_scoops() and scoops_left <= 0:
		_deplete()
	return payload


func is_held() -> bool:
	return _holder != null and is_instance_valid(_holder)


## Attaches this toy to the player's spring-follow carry rig.
func begin_hold(p: Player) -> void:
	if proxy_mode or depleted or encased or p == null:
		return
	_holder = p
	freeze = false
	sleeping = false
	add_collision_exception_with(p)
	gravity_scale = 0.0
	linear_damp = HOLD_LINEAR_DAMP
	angular_damp = HOLD_ANGULAR_DAMP


## Drives the held toy toward the camera carry offset. Returns false if it should auto-release.
func step_hold(_dt: float, cam: Camera3D, space: PhysicsDirectSpaceState3D) -> bool:
	if not is_held() or depleted or cam == null or space == null:
		return false
	var desired := cam.global_position + cam.global_basis * carry_offset
	var target := desired
	var excl: Array[RID] = [get_rid()]
	if is_instance_valid(_holder):
		excl.append(_holder.get_rid())
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, desired, 1)
	q.exclude = excl
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit.position
		var to_desired := desired - cam.global_position
		var full_len := to_desired.length()
		if full_len > 0.001:
			var dist := maxf(0.0, cam.global_position.distance_to(hit_pos) - HOLD_WALL_MARGIN)
			target = cam.global_position + (to_desired / full_len) * dist
	if global_position.distance_to(target) > HOLD_REACH:
		return false
	sleeping = false
	linear_velocity = ((target - global_position) * HOLD_GAIN).limit_length(HOLD_MAX_SPEED)
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()
		var target_basis := Basis.looking_at(fwd, Vector3.UP)
		var q_cur := global_basis.orthonormalized().get_rotation_quaternion()
		var q_tgt := target_basis.orthonormalized().get_rotation_quaternion()
		var q_err := q_tgt * q_cur.inverse()
		if q_err.w < 0.0:
			q_err = Quaternion(-q_err.x, -q_err.y, -q_err.z, -q_err.w)
		var angle := q_err.get_angle()
		if angle > 0.001:
			angular_velocity = q_err.get_axis() * minf(angle * 10.0, 12.0)
		else:
			angular_velocity = Vector3.ZERO
	return true


## Releases this toy back to normal physics with `drop_vel`.
func end_hold(drop_vel: Vector3) -> void:
	if _holder != null and is_instance_valid(_holder):
		remove_collision_exception_with(_holder)
	_holder = null
	gravity_scale = 1.0
	linear_damp = DEFAULT_LINEAR_DAMP
	angular_damp = DEFAULT_ANGULAR_DAMP
	linear_velocity = drop_vel
	_prev_speed = drop_vel.length()
	_ready_clock = 0.0
	sleeping = false


## Called by SiphonSprayer when a projectile impacts or splashes this toy.
func receive_shot(mat: int, st: Dictionary, hit_pos: Vector3, _hit_normal: Vector3, vel: Vector3, splash: bool) -> void:
	if proxy_mode or depleted:
		return
	if not is_held() and not encased and freeze and _terrain_ready:
		freeze = false
	if vel.length_squared() > 0.0001:
		sleeping = false
		if not freeze:
			apply_central_impulse(vel.normalized() * minf(mass * 0.45, 8.0))
	_on_shot(mat, st, hit_pos, vel, splash)


## Reads a chemistry field from `st`, accepting either StringName or String keys.
static func chem_field(st: Dictionary, key: StringName, fallback := 0.0) -> float:
	return float(st.get(key, st.get(String(key), fallback)))


## Effective oil concentration carried by a shot of `mat` and `st`.
static func shot_oil(mat: int, st: Dictionary) -> float:
	var oil := chem_field(st, &"oil", 0.0)
	return 1.0 if mat == Mat.FUEL else oil


## True when a shot carries reactive chemistry or liquid/fuel that can affect toys on splash.
static func has_reactive_chemistry(mat: int, st: Dictionary) -> bool:
	if mat == Mat.WATER or mat == Mat.FUEL:
		return true
	if chem_field(st, &"oil", 0.0) >= OIL_IGNITION:
		return true
	if chem_field(st, &"wetness", 0.0) >= 0.5:
		return true
	if chem_field(st, &"frost", 0.0) > OIL_FROST_GEL or chem_field(st, &"temperature", 20.0) <= 0.0:
		return true
	if chem_field(st, &"temperature", 20.0) >= 200.0 or chem_field(st, &"fire_strength", 0.0) >= 0.3:
		return true
	if chem_field(st, &"charge", 0.0) >= 0.3:
		return true
	return false


## Resolves a collider (or a WorldHazard's child HitBody on HAZARD_HIT_LAYER) to the target exposing receive_shot().
static func shot_target_of(col: Object) -> Object:
	if col == null:
		return null
	if col.has_method(&"receive_shot"):
		return col
	if col is CollisionObject3D and ((col as CollisionObject3D).collision_layer & HAZARD_HIT_LAYER) != 0:
		var p := (col as Node).get_parent()
		if p != null and p.has_method(&"receive_shot"):
			return p
	return null


## Delivers a chemistry splash at `center` within `radius` to every live ToyProp or WorldHazard overlapping the sphere.
static func splash_in_radius(space: PhysicsDirectSpaceState3D, center: Vector3, radius: float,
		mat: int, st: Dictionary, exclude: Object = null) -> void:
	if space == null or radius <= 0.0 or not has_reactive_chemistry(mat, st):
		return
	var ball := SphereShape3D.new()
	ball.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), center)
	q.collision_mask = BODY_LAYER | HAZARD_HIT_LAYER
	if exclude != null and is_instance_valid(exclude) and exclude is CollisionObject3D:
		q.exclude = [(exclude as CollisionObject3D).get_rid()]
	var seen := {}
	for hit in space.intersect_shape(q, 32):
		var col: Object = hit.collider
		if col == null or col == exclude:
			continue
		if col is Node and (col as Node).is_queued_for_deletion():
			continue
		var target := shot_target_of(col)
		if target == null or target == exclude or seen.has(target):
			continue
		if target is Node and (target as Node).is_queued_for_deletion():
			continue
		if target is ToyProp:
			var toy := target as ToyProp
			if toy.proxy_mode or toy.depleted:
				continue
			seen[target] = true
			toy.receive_shot(mat, st, center, Vector3.UP, Vector3.ZERO, true)
		else:
			seen[target] = true
			target.call(&"receive_shot", mat, st, center, Vector3.UP, Vector3.ZERO, true)


## VFX only play on a live toy that is in the open.
func is_vfx_live() -> bool:
	return not proxy_mode and not depleted and not encased


func _apply_mode() -> void:
	if not _cel_done and visual_root != null:
		_cel_done = true
		_enforce_cel_materials(visual_root)
	if proxy_mode:
		remove_from_group(&"magnetic_toy")
		freeze = true
		collision_layer = 0
		collision_mask = 0
		if siphon_area != null:
			siphon_area.monitoring = false
			siphon_area.monitorable = false
			siphon_area.collision_layer = 0
		if vfx_root != null:
			vfx_root.visible = false
			ElementalVfx.stop_all(vfx_root)
		set_physics_process(false)
		return
	mass = toy_mass
	collision_layer = BODY_LAYER
	collision_mask = BODY_MASK
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = DEFAULT_LINEAR_DAMP
	angular_damp = DEFAULT_ANGULAR_DAMP
	if _physics_mat == null:
		_physics_mat = PhysicsMaterial.new()
		_physics_mat.friction = 0.85
		_physics_mat.bounce = 0.1
	physics_material_override = _physics_mat
	if siphon_area != null:
		siphon_area.collision_layer = SIPHON_LAYER
		siphon_area.collision_mask = 0
		siphon_area.monitoring = true
		siphon_area.monitorable = true
	if vfx_root != null:
		vfx_root.visible = is_vfx_live()
		if not vfx_root.visible:
			ElementalVfx.stop_all(vfx_root)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if magnetic and not depleted:
		add_to_group(&"magnetic_toy")
	else:
		remove_from_group(&"magnetic_toy")
	if is_instance_valid(city) and is_instance_valid(city.world):
		if not city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.connect(_on_exploded)
	_ready_clock = READY_EVERY
	_update_terrain_ready()
	set_physics_process(true)


## Duplicates imported materials and clamps them below leaf_seed.glsl's 0.91 leaf mask.
## Called strictly on Visual so the RigidBody3D root's CollisionShape3D is never touched.
static func _enforce_cel_materials(root: Node) -> void:
	if root == null:
		return
	var trash: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CollisionObject3D or node is CollisionShape3D:
			trash.append(node)
			continue
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override is StandardMaterial3D:
				mi.material_override = _cel_safe(mi.material_override as StandardMaterial3D)
			if mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(i)
					if mat is StandardMaterial3D:
						mi.set_surface_override_material(i, _cel_safe(mat as StandardMaterial3D))
		for child in node.get_children():
			stack.append(child)
	for node in trash:
		if is_instance_valid(node):
			node.queue_free()


static func _cel_safe(src: StandardMaterial3D) -> StandardMaterial3D:
	var mat := src.duplicate() as StandardMaterial3D
	mat.roughness = minf(mat.roughness, 0.80)
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


## Living players within `radius` m when this toy is live, intact, and not carried by the player.
func _contact_players(radius: float) -> Array[Player]:
	var out: Array[Player] = []
	if proxy_mode or depleted or is_held() or not is_inside_tree():
		return out
	var tree := get_tree()
	if tree == null:
		return out
	var r2 := radius * radius
	for node in tree.get_nodes_in_group(&"player"):
		if node is Player:
			var p := node as Player
			if is_instance_valid(p) and not p.is_queued_for_deletion() and p.state != Player.DEAD \
					and p.global_position.distance_squared_to(global_position) <= r2:
				out.append(p)
	return out


func _update_terrain_ready() -> void:
	if encased:
		_terrain_ready = false
		freeze = true
		return
	if not is_instance_valid(city) or not is_instance_valid(city.world):
		_terrain_ready = false
		freeze = true
		return
	if is_instance_valid(city.flood) and (global_position.y <= city.flood.level - 0.5 or (buoyant and global_position.y <= city.flood.level + 0.6)):
		_terrain_ready = true
		freeze = false
		return
	var box := AABB(global_position - Vector3(0.8, 1.2, 0.8), Vector3(1.6, 2.4, 1.6))
	_terrain_ready = city.world.is_area_ready(box, true)
	freeze = not _terrain_ready


## Returns true while all crust probe points around this toy remain solid voxels (density >= 0.5).
func probe_encased() -> bool:
	if not encased:
		return false
	if not is_instance_valid(city) or not is_instance_valid(city.world):
		return true
	var base := global_position + ENCASED_PROBE_CENTER
	for off: Vector3 in ENCASED_PROBE_OFFSETS:
		if city.world.get_density(base + off) < 0.5:
			encased = false
			_update_terrain_ready()
			return false
	return true


func _physics_process(dt: float) -> void:
	if proxy_mode or depleted or not is_instance_valid(city):
		return
	if encased:
		freeze = true
		_encased_clock -= dt
		if _encased_clock <= 0.0:
			_encased_clock = ENCASED_PROBE_EVERY
			if probe_encased():
				return
		else:
			return
	if not is_held():
		var depth := city.flood.depth_at(global_position) if is_instance_valid(city.flood) else 0.0
		if depth > 0.0:
			freeze = false
			if buoyant:
				var submersion := clampf(depth / maxf(float_height, 0.1), 0.0, 1.6)
				apply_central_force(Vector3.UP * mass * 24.0 * submersion)
				apply_central_force(-linear_velocity * mass * 3.5)
				apply_torque(global_basis.y.cross(Vector3.UP) * mass * 6.0)
				_on_floating(depth, dt)
			else:
				apply_central_force(-linear_velocity * mass * 2.2)
				_on_submerged(depth, dt)
				if depth > sink_despawn_depth:
					_deplete()
					return
		else:
			if not is_instance_valid(city.flood) or (global_position.y > city.flood.level - 0.5 and not (buoyant and global_position.y <= city.flood.level + 0.6)):
				_ready_clock -= dt
				if _ready_clock <= 0.0:
					_ready_clock = READY_EVERY
					_update_terrain_ready()
			if upright_torque > 0.0 and not freeze:
				apply_torque(global_basis.y.cross(Vector3.UP) * mass * upright_torque)
	_tick_live(dt)
	_prev_speed = linear_velocity.length()


func _on_body_entered(_body: Node) -> void:
	if proxy_mode or depleted or encased or is_held():
		return
	_on_impact_collision(maxf(linear_velocity.length(), _prev_speed))


func _on_exploded(center: Vector3, radius: float, _res: Dictionary) -> void:
	if proxy_mode or depleted:
		return
	var reach := radius * Blast.REACH_SCALE
	var delta := global_position - center
	var dist := delta.length()
	if dist > reach:
		return
	var falloff := clampf(1.0 - dist / maxf(reach, 0.01), 0.1, 1.0)
	if not freeze and not is_held():
		sleeping = false
		var dir := delta / dist if dist > 0.01 else Vector3.UP
		dir = (dir + Vector3.UP * 0.45).normalized()
		apply_central_impulse(dir * minf(mass * 14.0, 350.0) * falloff)
	_on_nearby_blast(center, radius, dist)


func _deplete() -> void:
	if depleted:
		return
	depleted = true
	ElementalVfx.stop_all(self)
	remove_from_group(&"magnetic_toy")
	if _holder != null and is_instance_valid(_holder) and _holder.has_method(&"release_held_toy_if"):
		_holder.call(&"release_held_toy_if", self)
	_holder = null
	set_physics_process(false)
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if siphon_area != null:
		siphon_area.monitoring = false
		siphon_area.monitorable = false
		siphon_area.collision_layer = 0
	queue_free()


func _siphon_payload() -> Dictionary:
	return {}


func _tick_live(_dt: float) -> void:
	pass


func _on_submerged(_depth: float, _dt: float) -> void:
	pass


func _on_floating(_depth: float, _dt: float) -> void:
	pass


func _on_shot(_mat: int, _st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	pass


func _on_nearby_blast(_center: Vector3, _radius: float, _dist: float) -> void:
	pass


func _on_impact_collision(_speed: float) -> void:
	pass


func _on_scooped() -> void:
	pass


func _find_weather() -> Weather:
	if is_instance_valid(_weather):
		return _weather
	var n: Node = city if is_instance_valid(city) else get_parent()
	while n != null:
		for child in n.get_children():
			if child is Weather:
				_weather = child as Weather
				return _weather
		n = n.get_parent()
	return null
