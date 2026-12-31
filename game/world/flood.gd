class_name Flood
extends Node3D
## The flood: a visual-only CDLOD quadtree ocean surface at `level` (also the voxel world's flood_height).
## Permanent: it only rises. Gameplay physics (buoyancy, swimming, hazards) read scalar `level`.

@export var world: VoxelWorld
@export var material: ShaderMaterial

const ROOT_SIZE := 8192.0 ## metres; follows the camera and reaches past camera far (3000), so its edge is never seen
const SNAP := 256.0 ## world-space snap step (exact multiple of near/mid patch sizes & spacings) so waves never swim
const VERTEX_RES := 48 ## cells per full patch side (must be even for CDLOD morphing; half quadrant uses VERTEX_RES / 2)
const MAX_LOD := 7 ## lod 0 = 64 m (1.33 m vertex spacing) .. lod 7 = 8192 m
const MORPH_RANGE := 0.20 ## outer 20% of each LOD range morphs odd vertices onto the coarser neighbor grid
## Strugar CDLOD ranges (k = 2.5): satisfies ranges[L] + sqrt(2) * S_L < ranges[L + 1] * (1 - MORPH_RANGE)
## for zero 2-level jumps and crack-free seams at all altitudes.
const RANGES: Array[float] = [160.0, 320.0, 640.0, 1280.0, 2560.0, 5120.0, 10240.0, 20480.0]
const AABB_HALF_Y := 4.0 ## vertical AABB half-extent for frustum culling & custom_aabb around displaced wave crests
const HARMFUL_COLOR := Color(0.08, 0.07, 0.2) ## placeholder tell: dark indigo albedo while night water is harmful
const HARMFUL_CREST_COLOR := Color(0.09, 0.08, 0.24) ## keeps turbulent night wave crests cohesive with the indigo tell

var level := 0.0:
	set(v):
		level = v
		position.y = v
		if world:
			world.flood_height = v

var harmful := false:
	set(v):
		harmful = v
		_apply_color()

var sea_time := 0.0 ## continuous accumulated wave phase (never jumps when sea_speed changes)

var _base_water_color := Color(0.06, 0.28, 0.36)
var _sea_height := 0.28
var _sea_choppy := 2.2
var _sea_speed := 0.52
var _sea_freq := 0.135
var _sea_water_color := Color(0.32, 0.62, 0.48)
var _sea_foam := 0.05

var _full_mesh: PlaneMesh
var _half_mesh: PlaneMesh
var _pool: Array[MeshInstance3D] = []
var _active_count := 0
var _tween: Tween


func _ready() -> void:
	if material:
		material = material.duplicate()
		var c: Variant = material.get_shader_parameter(&"water_color")
		if c is Color:
			_base_water_color = c
	_full_mesh = _make_patch_mesh(VERTEX_RES)
	_half_mesh = _make_patch_mesh(VERTEX_RES / 2)
	level = level
	_apply_color()
	_apply_wave_params()
	_emit_fallback_root()


static func _make_patch_mesh(cells: int) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.subdivide_width = cells - 1
	plane.subdivide_depth = cells - 1
	return plane


## Updates the non-harmful base water color without overwriting the harmful tell while active.
func set_base_water_color(c: Color) -> void:
	_base_water_color = c
	_apply_color()


## Updates Seascape wave parameters smoothly (pushed by AtmosphereDirector across day/dusk/night and weather fronts).
func set_wave_state(height: float, choppy: float, speed: float, freq: float, crest_color: Color, foam_amount: float) -> void:
	_sea_height = maxf(height, 0.0)
	_sea_choppy = maxf(choppy, 0.5)
	_sea_speed = maxf(speed, 0.0)
	_sea_freq = maxf(freq, 0.01)
	_sea_water_color = crest_color
	_sea_foam = clampf(foam_amount, 0.0, 1.0)
	_apply_wave_params()


func _apply_color() -> void:
	if material:
		material.set_shader_parameter(&"water_color", HARMFUL_COLOR if harmful else _base_water_color)
		material.set_shader_parameter(&"sea_water_color", HARMFUL_CREST_COLOR if harmful else _sea_water_color)


func _apply_wave_params() -> void:
	if not material:
		return
	material.set_shader_parameter(&"sea_time", sea_time)
	material.set_shader_parameter(&"sea_height", _sea_height)
	material.set_shader_parameter(&"sea_choppy", _sea_choppy)
	material.set_shader_parameter(&"sea_freq", _sea_freq)
	material.set_shader_parameter(&"sea_water_color", HARMFUL_CREST_COLOR if harmful else _sea_water_color)
	material.set_shader_parameter(&"sea_foam", _sea_foam)


## Rises to `y` over `seconds`.
func rise_to(y: float, seconds: float) -> void:
	if _tween:
		_tween.kill()
	if seconds <= 0.0:
		level = y
		return
	_tween = create_tween()
	_tween.tween_property(self, ^"level", y, seconds)


## How far under water a point is; negative above it.
func depth_at(p: Vector3) -> float:
	return level - p.y


func _process(dt: float) -> void:
	sea_time += maxf(dt, 0.0) * _sea_speed * _sea_freq
	if material:
		material.set_shader_parameter(&"sea_time", sea_time)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_emit_fallback_root()
		return
	var cam_pos := cam.global_position
	position.x = snappedf(cam_pos.x, SNAP)
	position.z = snappedf(cam_pos.z, SNAP)
	_active_count = 0
	var frustum := cam.get_frustum()
	_select_lod(position.x, position.z, ROOT_SIZE, MAX_LOD, cam_pos, frustum)
	for i in range(_active_count, _pool.size()):
		_pool[i].visible = false


func _emit_fallback_root() -> void:
	_active_count = 0
	_emit_patch(position.x, position.z, ROOT_SIZE, MAX_LOD, false)
	for i in range(_active_count, _pool.size()):
		_pool[i].visible = false


func _select_lod(cx: float, cz: float, size: float, lod: int, cam_pos: Vector3, frustum: Array[Plane]) -> void:
	var half := size * 0.5
	var aabb := AABB(Vector3(cx - half, level - AABB_HALF_Y, cz - half), Vector3(size, AABB_HALF_Y * 2.0, size))
	if not _aabb_in_frustum(aabb, frustum):
		return
	if lod == 0 or not _within_sphere(cam_pos, aabb, RANGES[lod - 1]):
		_emit_patch(cx, cz, size, lod, false)
		return
	var child_size := half
	var q_off := size * 0.25
	var child_half := q_off
	for ox: float in [-1.0, 1.0]:
		for oz: float in [-1.0, 1.0]:
			var qx := cx + ox * q_off
			var qz := cz + oz * q_off
			var q_aabb := AABB(
				Vector3(qx - child_half, level - AABB_HALF_Y, qz - child_half),
				Vector3(child_size, AABB_HALF_Y * 2.0, child_size)
			)
			if not _aabb_in_frustum(q_aabb, frustum):
				continue
			if _within_sphere(cam_pos, q_aabb, RANGES[lod - 1]):
				_select_lod(qx, qz, child_size, lod - 1, cam_pos, frustum)
			else:
				_emit_patch(qx, qz, child_size, lod, true)


func _emit_patch(cx: float, cz: float, size: float, lod: int, is_half: bool) -> void:
	var m: MeshInstance3D
	if _active_count < _pool.size():
		m = _pool[_active_count]
	else:
		m = MeshInstance3D.new()
		m.name = &"Patch_%d" % _active_count
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = material
		add_child(m)
		_pool.append(m)
	_active_count += 1
	m.mesh = _half_mesh if is_half else _full_mesh
	if m.material_override != material:
		m.material_override = material
	m.position = Vector3(cx - position.x, 0.0, cz - position.z)
	m.scale = Vector3(size, 1.0, size)
	m.custom_aabb = AABB(Vector3(-0.5, -AABB_HALF_Y, -0.5), Vector3(1.0, AABB_HALF_Y * 2.0, 1.0))
	var max_d := RANGES[lod]
	var min_d := max_d * (1.0 - MORPH_RANGE)
	m.set_instance_shader_parameter(&"patch_size", size)
	m.set_instance_shader_parameter(&"patch_grid_res", float(VERTEX_RES / 2 if is_half else VERTEX_RES))
	m.set_instance_shader_parameter(&"min_lod_morph_distance", min_d)
	m.set_instance_shader_parameter(&"max_lod_morph_distance", max_d)
	m.visible = true


## Exact frustum-AABB overlap check (Godot Camera3D.get_frustum() plane normals point outward).
static func _aabb_in_frustum(aabb: AABB, frustum: Array[Plane]) -> bool:
	var pmin := aabb.position
	var pmax := aabb.end
	for plane: Plane in frustum:
		var n := plane.normal
		var neg := Vector3(
			pmin.x if n.x >= 0.0 else pmax.x,
			pmin.y if n.y >= 0.0 else pmax.y,
			pmin.z if n.z >= 0.0 else pmax.z
		)
		if plane.distance_to(neg) > 0.0:
			return false
	return true


static func _within_sphere(center: Vector3, aabb: AABB, radius: float) -> bool:
	return center.clamp(aabb.position, aabb.end).distance_squared_to(center) <= radius * radius
