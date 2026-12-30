class_name FuelDrumToy
extends ToyProp
## Fuel drum: a solid Mat.FUEL cylinder oozing oil vapour, giving oiled fuel scoops.


func _stamp_world() -> void:
	if not _world_ready():
		return
	var center := global_position + Vector3.UP * 0.45
	city.world.build_cylinder(Transform3D(Basis(), center), 0.48, 0.425, Mat.FUEL, true)
	city.world.add_element_sphere(global_position + Vector3(0, 0.25, 0), 1.1, {"oil": 1.0}, 20.0, 20.0)


func _clear_world() -> void:
	if _world_ready():
		city.world.dig_cylinder(Transform3D(Basis(), global_position + Vector3.UP * 0.45), 0.48, 0.425, 255, true)


func _siphon_payload() -> Dictionary:
	return {"material": Mat.FUEL, "state": {"oil": 1.0}, "amount": scoop_amount}


func _world_ready() -> bool:
	return is_instance_valid(city) and is_instance_valid(city.world)
