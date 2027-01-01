class_name ChargedRubber
extends Node
## Run-scoped registry of charged Rubber spots that catapult jumping players along the surface normal.

const LIFE := 20.0 ## seconds a charged spot stays active before expiring
const SCAN_EVERY := 0.5 ## seconds between scans for charged Rubber voxels near players
const CHARGE_THRESHOLD := 0.3 ## minimum voxel charge that activates a Rubber surface
const SCAN_RADIUS := 4.0 ## metres around each player scanned for charged Rubber surfaces
const SCAN_CHARGE_RADIUS := 1.0 ## cell-marking radius applied by the periodic scanner

@export var city: CityWorld

var _cells: Dictionary = {} ## Vector3i -> remaining lifetime (seconds)
var _spots: Array[Dictionary] = [] ## [{pos, radius, life, node}]
var _scan_acc := 0.0
var _particle_mesh: SphereMesh


func _ready() -> void:
	if city == null and get_parent() is CityWorld:
		city = get_parent() as CityWorld


func _exit_tree() -> void:
	clear()


## Marks every 1 m cell within `radius` of `at` as charged for `LIFE` seconds and shows cyan sparks.
func charge(at: Vector3, radius: float) -> void:
	var r := maxf(radius, 0.0)
	var r_sq := r * r
	var lo := Vector3i(floori(at.x - r), floori(at.y - r), floori(at.z - r))
	var hi := Vector3i(floori(at.x + r), floori(at.y + r), floori(at.z + r))
	for x in range(lo.x, hi.x + 1):
		var dx := maxf(maxf(float(x) - at.x, at.x - float(x + 1)), 0.0)
		for y in range(lo.y, hi.y + 1):
			var dy := maxf(maxf(float(y) - at.y, at.y - float(y + 1)), 0.0)
			for z in range(lo.z, hi.z + 1):
				var dz := maxf(maxf(float(z) - at.z, at.z - float(z + 1)), 0.0)
				if dx * dx + dy * dy + dz * dz <= r_sq:
					_cells[Vector3i(x, y, z)] = LIFE
	_add_spot(at, maxf(r, 0.5))


## Whether the 1 m cell containing `at` is currently charged.
func is_charged(at: Vector3) -> bool:
	return _cells.has(Vector3i(floori(at.x), floori(at.y), floori(at.z)))


## Clears all charged cells, timers, and placeholder particle nodes.
func clear() -> void:
	_cells.clear()
	_scan_acc = 0.0
	for spot in _spots:
		var node := spot.get("node") as CPUParticles3D
		if is_instance_valid(node):
			node.queue_free()
	_spots.clear()


func _physics_process(dt: float) -> void:
	if not _cells.is_empty():
		var expired: Array[Vector3i] = []
		for cell: Vector3i in _cells:
			var left := float(_cells[cell]) - dt
			if left <= 0.0:
				expired.append(cell)
			else:
				_cells[cell] = left
		for cell in expired:
			_cells.erase(cell)

	var i := _spots.size() - 1
	while i >= 0:
		var spot := _spots[i]
		var left := float(spot.life) - dt
		if left <= 0.0:
			var node := spot.get("node") as CPUParticles3D
			if is_instance_valid(node):
				node.queue_free()
			_spots.remove_at(i)
		else:
			spot.life = left
		i -= 1

	_scan_acc += dt
	if _scan_acc < SCAN_EVERY:
		return
	_scan_acc -= SCAN_EVERY
	_scan_near_players()


func _add_spot(at: Vector3, radius: float) -> void:
	for spot in _spots:
		if (spot.pos as Vector3).distance_squared_to(at) <= 1.0:
			spot.life = LIFE
			return
	var node := _spawn_particles(at, radius)
	_spots.append({"pos": at, "radius": radius, "life": LIFE, "node": node})


func _spawn_particles(at: Vector3, radius: float) -> CPUParticles3D:
	if _particle_mesh == null:
		var mesh := SphereMesh.new()
		mesh.radius = 0.08
		mesh.height = 0.16
		mesh.radial_segments = 6
		mesh.rings = 3
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.25, 0.9, 1.0, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = mat
		_particle_mesh = mesh
	var particles := CPUParticles3D.new()
	particles.mesh = _particle_mesh
	particles.amount = 14
	particles.lifetime = 0.6
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = clampf(radius * 0.6, 0.3, 1.5)
	particles.direction = Vector3.UP
	particles.spread = 35.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 0.6
	particles.initial_velocity_max = 1.6
	particles.emitting = true
	add_child(particles)
	particles.position = at
	particles.reset_physics_interpolation()
	return particles


func _scan_near_players() -> void:
	if city == null or city.world == null or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or not p.active or p.state == Player.DEAD or (p.city != null and p.city != city):
			continue
		var under := p.floor_contact()
		if not under.is_empty():
			var pos: Vector3 = under.get("position", p.global_position)
			var s := Surface.read(city, under.get("collider"), -1, pos)
			if s.material == Mat.RUBBER and float(s.charge) >= CHARGE_THRESHOLD:
				charge(pos, SCAN_CHARGE_RADIUS)
		var world3d := p.get_world_3d()
		if world3d == null:
			continue
		var space := world3d.direct_space_state
		var q := PhysicsRayQueryParameters3D.new()
		q.collision_mask = 1
		q.exclude = [p.get_rid()]
		var base := p.global_position
		for dx in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			for dz in [-3.0, -1.5, 0.0, 1.5, 3.0]:
				q.from = base + Vector3(dx, 2.5, dz)
				q.to = base + Vector3(dx, -3.5, dz)
				_check_ray(space, q)
		for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			q.from = base + Vector3.UP * Player.CHEST
			q.to = q.from + dir * SCAN_RADIUS
			_check_ray(space, q)


func _check_ray(space: PhysicsDirectSpaceState3D, q: PhysicsRayQueryParameters3D) -> void:
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var pos: Vector3 = hit.position
	var s := Surface.read(city, hit.get("collider"), -1, pos)
	if s.material < 0:
		s = Surface.read_hit(city, hit, true)
	if s.material == Mat.RUBBER and float(s.charge) >= CHARGE_THRESHOLD:
		charge(pos, SCAN_CHARGE_RADIUS)
