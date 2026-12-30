class_name ToyProp
extends Node3D
## Shared base for the five editor-authored elemental toys. Stamps a live voxel/chemistry payload into the city,
## replenishes it while alive, and exposes a Layer-5 SiphonArea the Siphon-Sprayer can draw scoops from.

const SIPHON_LAYER := 16 ## Layer 5, bit 16: queried only by SiphonSprayer.siphon_once()
const CHECK_EVERY := 0.5 ## seconds between core-density checks

@export var max_scoops := 3
@export var scoop_amount := 16
@export var blast_clear_pad := 1.5
@export var flood_clear_offset := 0.5

var city: CityWorld
var approach := Vector3.FORWARD
var proxy_mode := false
var scoops_left := 3
var depleted := false

@onready var visual_root: Node3D = get_node_or_null(^"Visual") as Node3D
@onready var siphon_area: Area3D = get_node_or_null(^"SiphonArea") as Area3D
@onready var vfx_root: Node3D = get_node_or_null(^"Vfx") as Node3D

var _stamped := false
var _cel_done := false
var _density_clock := 0.0


func _ready() -> void:
	_apply_mode()


## Binds this toy to a city run and its approach direction. Call before or after adding to the tree.
func setup(p_city: CityWorld, p_approach: Vector3, p_proxy := false) -> void:
	city = p_city
	approach = p_approach
	proxy_mode = p_proxy
	scoops_left = max_scoops
	if is_inside_tree():
		_apply_mode()


func can_siphon() -> bool:
	return not proxy_mode and not depleted and scoops_left > 0 and is_instance_valid(city)


## Takes one scoop of this toy's payload for the sprayer tank. Empty when it cannot give one.
func siphon_scoop() -> Dictionary:
	if not can_siphon():
		return {}
	scoops_left -= 1
	var payload := _siphon_payload()
	_on_scooped()
	if scoops_left <= 0:
		_deplete(true)
	return payload


func _apply_mode() -> void:
	if not _cel_done and visual_root != null:
		_cel_done = true
		_enforce_cel_materials(visual_root)
	if proxy_mode:
		if siphon_area != null:
			siphon_area.monitoring = false
			siphon_area.monitorable = false
			siphon_area.collision_layer = 0
		if vfx_root != null:
			vfx_root.visible = false
		set_physics_process(false)
		return
	if siphon_area != null:
		siphon_area.collision_layer = SIPHON_LAYER
		siphon_area.collision_mask = 0
		siphon_area.monitoring = true
		siphon_area.monitorable = true
	if vfx_root != null:
		vfx_root.visible = true
	set_physics_process(true)
	if is_instance_valid(city) and is_instance_valid(city.world):
		if not city.world.exploded.is_connected(_on_exploded):
			city.world.exploded.connect(_on_exploded)
		if not _stamped:
			_stamped = true
			_stamp_world()


## Duplicates imported materials and clamps them below leaf_seed.glsl's 0.91 leaf mask.
func _enforce_cel_materials(root: Node) -> void:
	if root == null:
		return
	var trash: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CollisionObject3D or node is CollisionShape3D:
			trash.append(node)
			continue
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.material_override is StandardMaterial3D:
				mi.material_override = _cel_safe(mi.material_override as StandardMaterial3D)
			if mi.mesh != null:
				for i in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(i)
					if mat is StandardMaterial3D:
						mi.set_surface_override_material(i, _cel_safe(mat as StandardMaterial3D))
		for child in node.get_children():
			stack.append(child)
	for node in trash:
		if is_instance_valid(node):
			node.queue_free()


func _cel_safe(src: StandardMaterial3D) -> StandardMaterial3D:
	var mat := src.duplicate() as StandardMaterial3D
	mat.roughness = minf(mat.roughness, 0.80)
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _physics_process(dt: float) -> void:
	if proxy_mode or depleted or not is_instance_valid(city):
		return
	if is_instance_valid(city.flood) and city.flood.level > global_position.y + flood_clear_offset:
		_deplete(false)
		return
	_tick_live(dt)
	_density_clock += dt
	if _density_clock >= CHECK_EVERY:
		_density_clock = 0.0
		if _uses_density_check() and is_instance_valid(city.world) and city.world.get_density(_core_check_pos()) < 0.5:
			_deplete(false)


func _on_exploded(center: Vector3, radius: float, _res: Dictionary) -> void:
	if depleted:
		return
	if global_position.distance_to(center) <= radius + blast_clear_pad:
		_deplete(false)


func _deplete(clear_voxels: bool) -> void:
	if depleted:
		return
	depleted = true
	set_physics_process(false)
	if siphon_area != null:
		siphon_area.monitoring = false
		siphon_area.monitorable = false
		siphon_area.collision_layer = 0
	if clear_voxels:
		_clear_world()
	queue_free()


func _stamp_world() -> void:
	pass


func _clear_world() -> void:
	pass


func _siphon_payload() -> Dictionary:
	return {}


func _tick_live(_dt: float) -> void:
	pass


func _uses_density_check() -> bool:
	return true


func _core_check_pos() -> Vector3:
	return global_position + Vector3.UP * 0.45


func _on_scooped() -> void:
	pass
