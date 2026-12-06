class_name OilSplatter
extends Node
## When an explosion breaks or erupts from an oily material (such as a fuel drum), splatters an oil coating onto
## surrounding surfaces through Budget.

const RADIUS := 2.5 ## metres of splatter around the blast
const LIFE := 0.5
const RATE := 20.0

var city: CityWorld


func _ready() -> void:
	if city and city.world:
		city.world.exploded.connect(_on_exploded)


func _on_exploded(at: Vector3, radius: float, info: Dictionary) -> void:
	if city == null or city.world == null:
		return
	if not _is_oily_blast(at, info):
		return
	var r := maxf(RADIUS, radius * 1.5) # past the blast crater: coats the rim
	Budget.ask(&"blast", func() -> void:
		if is_instance_valid(city) and is_instance_valid(city.world):
			city.world.add_element_sphere(at, r, {"oil": 1.0}, LIFE, RATE))


func _is_oily_blast(_at: Vector3, info: Dictionary) -> bool:
	var mat_set := city.world.material_set
	if mat_set == null:
		return false
	var src := int(info.get("material", -1))
	if src >= 0 and src < mat_set.materials.size():
		var src_def: VoxelMaterialDef = mat_set.materials[src]
		if src_def != null and src_def.chem_oily:
			return true
	var removed: Dictionary = info.get("removed", {})
	for k in removed:
		var id := int(k)
		if id >= 0 and id < mat_set.materials.size():
			var def: VoxelMaterialDef = mat_set.materials[id]
			if def != null and def.chem_oily:
				return true
	return false
