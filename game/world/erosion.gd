class_name Erosion
extends Node
## Harmful night water dissolves submerged buoyant voxels of floating VoxelFragment bodies and rolls them with storm
## chop. Static terrain never erodes, and Sea-Ice (Mat.ICE) is handled separately by SeaIce.

const TIMBER_RATE := 0.043 ## fraction of submerged Timber volume removed per second at nightfall (1/s)
const RATE := {
	Mat.FOAM: 1.35,
	Mat.TIMBER: TIMBER_RATE,
	Mat.RUBBER: TIMBER_RATE / 4.0,
} ## material id -> submerged volume fraction dissolved per second at ramp 1.0 (per-voxel rate, s^-1)
const RAMP_END := 0.75 ## night progress where the erosion multiplier finishes ramping from 1x to 4x
const CHOP := 0.14 ## angular rolling impulse scale (relative to body inertia) while night water is harmful
const EVERY := 0.5 ## seconds between erosion and chop ticks
const ERODE_POWER := 2 ## covers H1 Foam and H2 Timber/Rubber while leaving H3+ materials intact
const MAX_DIGS_PER_TICK := 6 ## cap on dig_sphere calls per raft per tick
const SAMPLE_STEP := 0.75 ## target metres between interior submerged-volume samples
const MAX_AXIS_SAMPLES := 6 ## cap on samples per axis for large rafts
const MIN_RADIUS := 0.45 ## minimum carve radius so spheres reliably reach 0.5 m voxel centers
const MAX_RADIUS := 1.35 ## maximum carve radius per bite

@export var city: CityWorld
var clock: RunClock ## optional explicit clock; otherwise resolved from city's parent

var _acc := 0.0
var _time := 0.0
var _debt: Dictionary = {} ## body instance id -> pending m^3 to dissolve
var _cursor: Dictionary = {} ## body instance id -> rolling vertex cursor


## Erosion speed multiplier across a night: 1.0 at nightfall, ramping linearly to 4.0 at RAMP_END.
static func ramp(night_progress: float) -> float:
	return 1.0 + 3.0 * clampf(night_progress / RAMP_END, 0.0, 1.0)


func _ready() -> void:
	if city:
		city.ready.connect(func() -> void:
			if is_instance_valid(city.bodies):
				city.bodies.body_gone.connect(_on_body_gone),
			CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	clear()


## Resets accumulated erosion timers, pending volume debt, and sample cursors.
func clear() -> void:
	_acc = 0.0
	_time = 0.0
	_debt.clear()
	_cursor.clear()


func _on_body_gone(b: RigidBody3D) -> void:
	var id := b.get_instance_id()
	_debt.erase(id)
	_cursor.erase(id)


func _clock() -> RunClock:
	if is_instance_valid(clock):
		return clock
	var parent := city.get_parent() if city else null
	if parent:
		for n in parent.get_children():
			if n is RunClock:
				clock = n
				return clock
	return null


func _night_progress() -> float:
	var rc := _clock()
	if rc and rc.phase == RunClock.NIGHT:
		return rc.phase_progress()
	return 0.0


func _physics_process(dt: float) -> void:
	if city == null or city.flood == null or not city.flood.harmful:
		return
	_time += dt
	_acc += dt
	if _acc < EVERY:
		return
	var step_dt := _acc
	_acc = 0.0
	var level := city.flood.level
	var mult := ramp(_night_progress())
	for b: RigidBody3D in city.bodies.all():
		if not is_instance_valid(b) or b.is_queued_for_deletion() or b.freeze:
			continue
		var f := city.bodies.fragment_of(b)
		if f == null or f.get_volume() <= 0.0:
			continue
		var mesh_node := b.get_node_or_null(^"VoxelMesh") as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var local_box := mesh_node.get_aabb()
		var xf := b.global_transform
		var world_box := xf * local_box
		if world_box.position.y >= level:
			continue
		if world_box.end.y > level:
			_apply_chop(b, local_box)
		if not _has_erodible_material(f):
			continue
		_erode_body(b, f, mesh_node.mesh, local_box, xf, world_box, level, mult, step_dt)


func _has_erodible_material(f: VoxelFragment) -> bool:
	var mats := f.get_materials()
	for id: int in RATE:
		if float(mats.get(id, 0.0)) > 0.0:
			return true
	return false


func _apply_chop(b: RigidBody3D, local_box: AABB) -> void:
	if CHOP <= 0.0:
		return
	var span := minf(local_box.size.x, local_box.size.z)
	if span <= 0.0:
		return
	var id := b.get_instance_id()
	var phase := _time * 1.1 + float(id % 97) * 0.73
	var roll := sin(phase)
	var pitch := cos(phase * 0.73 + 1.3) * 0.65
	var inertia_est := maxf(b.mass * (span * span + local_box.size.y * local_box.size.y) / 12.0, 0.01)
	var axis := Vector3(roll, 0.0, pitch)
	b.sleeping = false
	b.apply_torque_impulse(axis * inertia_est * CHOP * EVERY)


func _erode_body(b: RigidBody3D, f: VoxelFragment, mesh: Mesh, local_box: AABB, xf: Transform3D,
		world_box: AABB, level: float, mult: float, step_dt: float) -> void:
	var id := b.get_instance_id()
	var vol := f.get_volume()
	var rate_vol := _submerged_rate_volume(f, local_box, xf, world_box, level, vol)
	if rate_vol <= 0.0:
		return
	var debt := float(_debt.get(id, 0.0)) + rate_vol * mult * step_dt
	if debt <= 0.0:
		_debt[id] = debt
		return
	var pts := _submerged_surface_points(f, mesh, local_box, xf, level, id)
	if pts.is_empty():
		_debt[id] = debt
		return
	var digs := 0
	var idx := 0
	var misses := 0
	while debt > 0.0 and digs < MAX_DIGS_PER_TICK and misses < pts.size():
		var wp := pts[idx % pts.size()]
		idx += 1
		var mat := f.get_material(wp)
		if not RATE.has(mat):
			misses += 1
			continue
		var radius := clampf(pow(maxf(debt, 0.02) / 2.094, 1.0 / 3.0), MIN_RADIUS, MAX_RADIUS)
		# VoxelFragment.dig_sphere has no material mask: use power 1 for Foam (H1) so H2 non-erodible
		# materials (Ice, Fuel, Glass) are untouched, and cap radius to MIN_RADIUS when a Timber/Rubber
		# carve would overlap a non-erodible neighbor. Full material-masked carving is a follow-up (Task 17).
		var power := 1 if mat == Mat.FOAM else ERODE_POWER
		if power > 1 and radius > MIN_RADIUS and _has_non_erodible_neighbor(f, wp, radius):
			radius = MIN_RADIUS
		var res := f.dig_sphere(wp, radius, power)
		if bool(res.get("empty", false)):
			_debt.erase(id)
			_cursor.erase(id)
			return
		var lost := float(res.get("volume", 0.0))
		if lost > 0.0:
			debt -= lost
			digs += 1
		else:
			misses += 1
	# Cap negative debt to 8 s of current rate so a quantized 0.5 m bite cannot stall a tiny remnant for 20+ s.
	_debt[id] = maxf(debt, -rate_vol * mult * 8.0)


func _submerged_rate_volume(f: VoxelFragment, local_box: AABB, xf: Transform3D,
		world_box: AABB, level: float, vol: float) -> float:
	var sz := local_box.size
	var nx := clampi(ceili(sz.x / SAMPLE_STEP), 1, MAX_AXIS_SAMPLES)
	var ny := clampi(ceili(sz.y / SAMPLE_STEP), 2, MAX_AXIS_SAMPLES)
	var nz := clampi(ceili(sz.z / SAMPLE_STEP), 1, MAX_AXIS_SAMPLES)
	var step := Vector3(sz.x / float(nx), sz.y / float(ny), sz.z / float(nz))
	var cell_h := maxf(minf(step.x, minf(step.y, step.z)), 0.01)
	var half_h := maxf(cell_h * 0.5, 0.005)
	var solid := 0
	var sub_solid := 0
	var weighted := 0.0
	for ix in nx:
		for iy in ny:
			for iz in nz:
				var lp := local_box.position + Vector3(ix + 0.5, iy + 0.5, iz + 0.5) * step
				var wp := xf * lp
				if f.get_density(wp) < 0.5:
					continue
				solid += 1
				var sub := clampf((level - (wp.y - half_h)) / (half_h * 2.0), 0.0, 1.0)
				if sub <= 0.0:
					continue
				sub_solid += 1
				var mat_p := wp if wp.y < level else Vector3(wp.x, (minf(wp.y + half_h, level) + (wp.y - half_h)) * 0.5, wp.z)
				var mat := f.get_material(mat_p)
				if mat < 0:
					mat = f.get_material(wp)
				weighted += sub * float(RATE.get(mat, 0.0))
	if solid > 0 and sub_solid > 0:
		return vol * (weighted / float(solid))
	var under := clampf((level - world_box.position.y) / maxf(world_box.size.y, 0.01), 0.0, 1.0)
	var mats := f.get_materials()
	var mat_rate := 0.0
	for mat_id: int in RATE:
		mat_rate += float(mats.get(mat_id, 0.0)) * float(RATE[mat_id])
	return mat_rate * under


func _has_non_erodible_neighbor(f: VoxelFragment, wp: Vector3, radius: float) -> bool:
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		var p := wp + d * radius
		if f.get_density(p) >= 0.5 and not RATE.has(f.get_material(p)):
			return true
	return false


func _submerged_surface_points(f: VoxelFragment, mesh: Mesh, local_box: AABB, xf: Transform3D,
		level: float, id: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var want := MAX_DIGS_PER_TICK * 3
	if mesh.get_surface_count() > 0:
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] if arrays.size() > Mesh.ARRAY_VERTEX else PackedVector3Array()
		var n := verts.size()
		if n > 0:
			var start := int(_cursor.get(id, 0)) % n
			# Jump across the mesh with a large step so bites spread evenly over the whole submerged surface.
			var hop := maxi(1, roundi(float(n) * 0.618034))
			while hop > 1 and _gcd(hop, n) != 1:
				hop -= 1
			var tries := mini(n, 96)
			var i := start
			for _k in tries:
				if out.size() >= want:
					break
				var wp := xf * verts[i]
				if wp.y < level and RATE.has(f.get_material(wp)):
					out.append(wp)
				i = (i + hop) % n
			_cursor[id] = i
	if not out.is_empty():
		return out
	# Fallback if remeshing temporarily leaves no sampled surface vertex below the waterline.
	var sz := local_box.size
	var nx := clampi(ceili(sz.x / SAMPLE_STEP), 1, 4)
	var ny := clampi(ceili(sz.y / SAMPLE_STEP), 1, 3)
	var nz := clampi(ceili(sz.z / SAMPLE_STEP), 1, 4)
	var step := Vector3(sz.x / float(nx), sz.y / float(ny), sz.z / float(nz))
	for ix in nx:
		for iy in ny:
			for iz in nz:
				var wp := xf * (local_box.position + Vector3(ix + 0.5, iy + 0.5, iz + 0.5) * step)
				if wp.y < level and f.get_density(wp) >= 0.5 and RATE.has(f.get_material(wp)):
					out.append(wp)
	return out


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var t := a % b
		a = b
		b = t
	return a
