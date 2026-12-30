class_name RubberBumperToy
extends ToyProp
## Rubber bumper pad: a stamped Mat.RUBBER plate that can be tilted along the approach and sparks when charged.

const SPARK_EVERY := 0.25 ## seconds between charged-rubber checks (4 Hz)

@export var tilt_deg := 0.0

var _spark_clock := 0.0
@onready var charged_sparks: GPUParticles3D = get_node_or_null(^"Vfx/ChargedSparks") as GPUParticles3D


func _apply_mode() -> void:
	_orient()
	super._apply_mode()


func _stamp_world() -> void:
	if not _world_ready():
		return
	city.world.build_box(global_transform.translated_local(Vector3(0, 0.28, 0)), Vector3(0.68, 0.28, 0.68), Mat.RUBBER, true)


func _orient() -> void:
	var yaw := atan2(approach.x, approach.z)
	global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))


func _tick_live(dt: float) -> void:
	_spark_clock -= dt
	if _spark_clock > 0.0:
		return
	_spark_clock = SPARK_EVERY
	if charged_sparks == null or not _world_ready():
		return
	var charged := is_instance_valid(city.charged_rubber) \
		and city.charged_rubber.is_charged(global_position + Vector3.UP * 0.4)
	charged_sparks.emitting = charged


func _clear_world() -> void:
	if _world_ready():
		city.world.dig_box(global_transform.translated_local(Vector3(0, 0.28, 0)),
			Vector3(0.68, 0.28, 0.68), 255, true)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.RUBBER, "state": {}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
