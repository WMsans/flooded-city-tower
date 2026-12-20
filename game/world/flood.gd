class_name Flood
extends Node3D
## The flood: one flat plane at `level`, which is also the voxel world's flood_height. Permanent: it only rises.

@export var world: VoxelWorld
@export var material: ShaderMaterial

const SIZE := 8000.0 ## metres; it follows the camera and reaches past the camera's far (3000), so its edge is never seen
const SNAP := 16.0 ## it moves in steps, so the waves do not swim with the camera
const HARMFUL_COLOR := Color(0.08, 0.07, 0.2) ## placeholder tell: dark indigo albedo while night water is harmful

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

var _base_water_color := Color(0.06, 0.28, 0.36)
var _tween: Tween


func _ready() -> void:
	if material:
		material = material.duplicate()
		var c: Variant = material.get_shader_parameter(&"water_color")
		if c is Color:
			_base_water_color = c
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	plane.material = material
	var m := MeshInstance3D.new()
	m.name = &"Surface"
	m.mesh = plane
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	level = level
	_apply_color()


## Updates the non-harmful base water color without overwriting the harmful tell while active.
func set_base_water_color(c: Color) -> void:
	_base_water_color = c
	_apply_color()


func _apply_color() -> void:
	if material:
		material.set_shader_parameter(&"water_color", HARMFUL_COLOR if harmful else _base_water_color)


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


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		position.x = snappedf(cam.global_position.x, SNAP)
		position.z = snappedf(cam.global_position.z, SNAP)
