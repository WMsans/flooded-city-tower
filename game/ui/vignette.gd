class_name Vignette
extends ColorRect
## Screen-edge vignette overlay driven by exposure and hazard states via shader uniforms.

const MAX_EDGE_ALPHA := 0.65
const KINDS: Array[StringName] = [&"hurt", &"night_water", &"cold", &"heat", &"fire", &"shock"]

var _tints := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_tint(kind: StringName, amount: float) -> void:
	if not kind in KINDS:
		return
	var v := clampf(amount, 0.0, 1.0)
	if _tints.has(kind) and is_equal_approx(float(_tints[kind]), v):
		return # unchanged: skip the shader parameter push
	_tints[kind] = v
	var mat := material as ShaderMaterial
	if mat:
		mat.set_shader_parameter(kind, v)


func get_tint(kind: StringName) -> float:
	return float(_tints.get(kind, 0.0))
