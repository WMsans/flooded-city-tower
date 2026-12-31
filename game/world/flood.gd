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
var _pk_key := PackedInt64Array() # per pool slot: last patch cell/LOD/mesh key applied
var _pk_live := PackedByteArray() # slot has an applied patch this frame
var _st_cx := PackedFloat64Array() # traversal stack
var _st_cz := PackedFloat64Array()
var _st_size := PackedFloat64Array()
var _st_lod := PackedInt32Array()
var _st_half := PackedByteArray()
var _snap_x := NAN
var _snap_z := NAN
var _planes := PackedFloat32Array() # 6 planes packed x, y, z, d per frame
var _last_cam_xform := Transform3D()
var _has_cam_xform := false
var _last_cam_fov := -1.0
var _last_level := NAN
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
	var cam_xform := cam.global_transform
	if _has_cam_xform and level == _last_level and cam_xform == _last_cam_xform and cam.fov == _last_cam_fov:
		return # nothing in view moved: the patches from last frame are still exact
	_last_level = level
	_has_cam_xform = true
	_last_cam_xform = cam_xform
	_last_cam_fov = cam.fov
	var cam_pos := cam.global_position
	var sx := snappedf(cam_pos.x, SNAP)
	var sz := snappedf(cam_pos.z, SNAP)
	if sx != _snap_x or sz != _snap_z:
		_snap_x = sx
		_snap_z = sz
		position.x = sx
		position.z = sz
		for i in _pk_live.size():
			_pk_live[i] = 0 # local positions moved with the snap
	_select_lod(cam, cam_pos)
	for i in range(_active_count, _pool.size()):
		if _pool[i].visible:
			_pool[i].visible = false
		if i < _pk_live.size():
			_pk_live[i] = 0


func _emit_fallback_root() -> void:
	_active_count = 0
	_emit_patch(position.x, position.z, ROOT_SIZE, MAX_LOD, false)
	for i in range(_active_count, _pool.size()):
		if _pool[i].visible:
			_pool[i].visible = false
		if i < _pk_live.size():
			_pk_live[i] = 0
	_has_cam_xform = false


# Quadtree LOD selection over the camera frustum. The traversal is iterative and allocation-free (an explicit
# stack in packed arrays), planes live in a flat float array, and each patch slot remembers one integer key so
# unchanged patches cost a single compare. The scene is a flat sea plane: all patches sit at the same level y.
func _select_lod(cam: Camera3D, cam_pos: Vector3) -> void:
	var f: Array[Plane] = cam.get_frustum()
	var np := f.size()
	_planes.resize(np * 4)
	for i in np:
		var pl: Plane = f[i]
		_planes[i * 4] = pl.normal.x
		_planes[i * 4 + 1] = pl.normal.y
		_planes[i * 4 + 2] = pl.normal.z
		_planes[i * 4 + 3] = pl.d
	var y0 := level - AABB_HALF_Y
	var y1 := level + AABB_HALF_Y
	var cx := position.x
	var cz := position.z
	var cam_x := cam_pos.x
	var cam_y := cam_pos.y
	var cam_z := cam_pos.z
	# Explicit stack of (cx, cz, size, lod, is_half); the root is size ROOT_SIZE at MAX_LOD.
	_st_cx.resize(64)
	_st_cz.resize(64)
	_st_size.resize(64)
	_st_lod.resize(64)
	_st_half.resize(64)
	var top := 1
	_st_cx[0] = cx
	_st_cz[0] = cz
	_st_size[0] = ROOT_SIZE
	_st_lod[0] = MAX_LOD
	_st_half[0] = 0
	_active_count = 0
	while top > 0:
		top -= 1
		var px := _st_cx[top]
		var pz := _st_cz[top]
		var size := _st_size[top]
		var lod := _st_lod[top]
		var is_half := _st_half[top] != 0
		var half := size * 0.5
		if not _box_in_frustum(px - half, y0, pz - half, px + half, y1, pz + half, np):
			continue
		var r := RANGES[lod - 1] if lod > 0 else 0.0
		var qx0 := clampf(cam_x, px - half, px + half)
		var qy0 := clampf(cam_y, y0, y1)
		var qz0 := clampf(cam_z, pz - half, pz + half)
		var inside := lod > 0 and (cam_x - qx0) * (cam_x - qx0) + (cam_y - qy0) * (cam_y - qy0) + (cam_z - qz0) * (cam_z - qz0) <= r * r
		if not inside:
			_emit_patch(px, pz, size, lod, is_half)
			continue
		var cs := half
		var off := size * 0.25
		for oz: float in [-1.0, 1.0]:
			var qz := pz + oz * off
			for ox: float in [-1.0, 1.0]:
				var qx := px + ox * off
				if top >= _st_cx.size():
					_st_cx.resize(top + 16)
					_st_cz.resize(top + 16)
					_st_size.resize(top + 16)
					_st_lod.resize(top + 16)
					_st_half.resize(top + 16)
				_st_cx[top] = qx
				_st_cz[top] = qz
				_st_size[top] = cs
				_st_lod[top] = lod - 1
				_st_half[top] = 1
				top += 1


func _box_in_frustum(minx: float, miny: float, minz: float, maxx: float, maxy: float, maxz: float, nplanes: int) -> bool:
	for i in nplanes:
		var nx := _planes[i * 4]
		var ny := _planes[i * 4 + 1]
		var nz := _planes[i * 4 + 2]
		var px := minx if nx >= 0.0 else maxx
		var py := miny if ny >= 0.0 else maxy
		var pz := minz if nz >= 0.0 else maxz
		if nx * px + ny * py + nz * pz - _planes[i * 4 + 3] > 0.0:
			return false
	return true


func _emit_patch(cx: float, cz: float, size: float, lod: int, is_half: bool) -> void:
	var idx := _active_count
	_active_count += 1
	# Cell index in 32 m units relative to the snapped root centre, plus lod and mesh kind, packs into one int.
	var key := (lod << 20) | ((1 if is_half else 0) << 19) | ((int(round((cx - position.x) * 0.03125)) & 511) << 10) | (int(round((cz - position.z) * 0.03125)) & 511)
	if idx < _pool.size():
		if _pk_live[idx] == 1 and _pk_key[idx] == key:
			return
		var m0 := _pool[idx]
		_pk_live[idx] = 1
		_pk_key[idx] = key
		_apply_patch(m0, cx, cz, size, lod, is_half)
		return
	var m := MeshInstance3D.new()
	m.name = &"Patch_%d" % idx
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.material_override = material
	add_child(m)
	_pool.append(m)
	_pk_key.resize(idx + 1)
	_pk_live.resize(idx + 1)
	_pk_live[idx] = 1
	_pk_key[idx] = key
	_apply_patch(m, cx, cz, size, lod, is_half)


func _apply_patch(m: MeshInstance3D, cx: float, cz: float, size: float, lod: int, is_half: bool) -> void:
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
	if not m.visible:
		m.visible = true
