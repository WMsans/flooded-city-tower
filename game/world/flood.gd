class_name Flood
extends Node3D
## The flood: one flat plane at `level`, which is also the voxel world's flood_height. Permanent: it only rises.

@export var world: VoxelWorld
@export var material: ShaderMaterial

const SIZE := 8000.0 ## metres; it follows the camera and reaches past the camera's far (3000), so its edge is never seen
const SNAP := 16.0 ## it moves in steps, so the waves do not swim with the camera

var level := 0.0:
	set(v):
		level = v
		position.y = v
		if world:
			world.flood_height = v

var _tween: Tween


func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	plane.material = material
	var m := MeshInstance3D.new()
	m.name = &"Surface"
	m.mesh = plane
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	level = level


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
