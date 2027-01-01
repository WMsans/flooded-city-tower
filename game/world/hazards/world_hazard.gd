class_name WorldHazard
extends Node3D
## Shared base for anchored, non-carryable environmental hazard sites.
## Subclasses build procedural cel-shaded visuals, attach HitBody / SiphonArea shapes,
## and override the virtual hooks below. Proxies suppress physics, hit/siphon layers, and VFX.

const HIT_LAYER := 32 ## Layer 6, bit 32: targeted by SiphonSprayer and ToyProp.splash_in_radius()
const PROXY_RANGE := 85.0 ## m visibility_range_end while in distant proxy mode
const PROXY_MARGIN := 15.0 ## m fade margin past PROXY_RANGE

signal cleared(site_id: StringName)

@export var max_scoops := -1 ## negative = unlimited anchored hazard; 0 = non-siphonable

var site_id: StringName = &""
var city: CityWorld
var proxy_mode := false
var cleared_flag := false
var surface_normal := Vector3.UP
var scoops_left := -1

var visual_root: Node3D
var vfx_root: Node3D
var hit_body: StaticBody3D
var siphon_area: Area3D

var _built := false
var _cel_done := false


func _ready() -> void:
	_apply_mode()


## Binds this hazard to a city run, site id, surface normal, yaw, and proxy mode. Call before or after adding to tree.
func setup(p_city: CityWorld, p_site_id: StringName, p_normal: Vector3, p_yaw: float, p_proxy := false) -> void:
	city = p_city
	site_id = p_site_id
	surface_normal = p_normal.normalized() if p_normal.length_squared() > 0.0001 else Vector3.UP
	rotation = Vector3(0.0, p_yaw, 0.0)
	proxy_mode = p_proxy
	scoops_left = max_scoops
	if is_inside_tree():
		_apply_mode()


func has_unlimited_scoops() -> bool:
	return max_scoops < 0


func can_siphon() -> bool:
	return not proxy_mode and not cleared_flag and max_scoops != 0 \
		and (has_unlimited_scoops() or scoops_left > 0) and is_instance_valid(city)


## Takes one scoop of this hazard's payload for the sprayer tank. Empty when unavailable.
func siphon_scoop() -> Dictionary:
	if not can_siphon():
		return {}
	var payload := _siphon_payload()
	if payload.is_empty():
		return {}
	if not has_unlimited_scoops():
		scoops_left -= 1
		if scoops_left <= 0:
			mark_cleared()
	return payload


## Called by SiphonSprayer or ToyProp.splash_in_radius() when a shot hits or splashes this hazard.
func receive_shot(mat: int, st: Dictionary, hit_pos: Vector3, _hit_normal: Vector3, vel: Vector3, splash: bool) -> void:
	if proxy_mode or cleared_flag:
		return
	_on_shot(mat, st, hit_pos, vel, splash)


## Permanently clears this hazard site, disabling collision/processing, emitting cleared(site_id), and freeing it.
func mark_cleared() -> void:
	if cleared_flag:
		return
	cleared_flag = true
	set_physics_process(false)
	_disable_colliders()
	if vfx_root != null:
		vfx_root.visible = false
	ElementalVfx.stop_all(self)
	cleared.emit(site_id)
	queue_free()


func _physics_process(dt: float) -> void:
	if proxy_mode or cleared_flag or not is_instance_valid(city):
		return
	_tick_live(dt)


func _apply_mode() -> void:
	_ensure_roots()
	if not _built:
		_built = true
		_build_visuals()
	if not _cel_done and visual_root != null:
		_cel_done = true
		ToyProp._enforce_cel_materials(visual_root)
	if cleared_flag:
		_disable_colliders()
		if vfx_root != null:
			vfx_root.visible = false
		ElementalVfx.stop_all(self)
		set_physics_process(false)
		return
	if proxy_mode:
		_set_visibility_range(visual_root, PROXY_RANGE)
		_disable_colliders()
		if vfx_root != null:
			vfx_root.visible = false
		ElementalVfx.stop_all(self)
		set_physics_process(false)
		return
	_set_visibility_range(visual_root, 0.0)
	_enable_colliders()
	if vfx_root != null:
		vfx_root.visible = true
	set_physics_process(true)


func _ensure_roots() -> void:
	if visual_root == null:
		visual_root = get_node_or_null(^"Visual") as Node3D
		if visual_root == null:
			visual_root = Node3D.new()
			visual_root.name = &"Visual"
			add_child(visual_root)
	if vfx_root == null:
		vfx_root = get_node_or_null(^"Vfx") as Node3D
		if vfx_root == null:
			vfx_root = Node3D.new()
			vfx_root.name = &"Vfx"
			add_child(vfx_root)
	if hit_body == null:
		hit_body = get_node_or_null(^"HitBody") as StaticBody3D
		if hit_body == null:
			hit_body = StaticBody3D.new()
			hit_body.name = &"HitBody"
			hit_body.collision_layer = HIT_LAYER
			hit_body.collision_mask = 0
			add_child(hit_body)
	if max_scoops != 0 and siphon_area == null:
		siphon_area = get_node_or_null(^"SiphonArea") as Area3D
		if siphon_area == null:
			siphon_area = Area3D.new()
			siphon_area.name = &"SiphonArea"
			siphon_area.collision_layer = ToyProp.SIPHON_LAYER
			siphon_area.collision_mask = 0
			add_child(siphon_area)


func _enable_colliders() -> void:
	if hit_body != null:
		hit_body.collision_layer = HIT_LAYER
		hit_body.collision_mask = 0
		_set_shapes_disabled(hit_body, false)
	if siphon_area != null:
		var siphonable := max_scoops != 0
		siphon_area.collision_layer = ToyProp.SIPHON_LAYER if siphonable else 0
		siphon_area.collision_mask = 0
		siphon_area.monitoring = siphonable
		siphon_area.monitorable = siphonable
		_set_shapes_disabled(siphon_area, not siphonable)


func _disable_colliders() -> void:
	if hit_body != null:
		hit_body.collision_layer = 0
		hit_body.collision_mask = 0
		_set_shapes_disabled(hit_body, true)
	if siphon_area != null:
		siphon_area.collision_layer = 0
		siphon_area.collision_mask = 0
		siphon_area.monitoring = false
		siphon_area.monitorable = false
		_set_shapes_disabled(siphon_area, true)


func _set_shapes_disabled(root: Node, disabled: bool) -> void:
	for child in root.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = disabled


func _set_visibility_range(root: Node, dist: float) -> void:
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D:
			var gi := node as GeometryInstance3D
			gi.visibility_range_end = dist
			gi.visibility_range_end_margin = PROXY_MARGIN if dist > 0.0 else 0.0
		for child in node.get_children():
			stack.append(child)


## Safely returns all living Player nodes within `radius` m of this hazard.
func _players_within(radius: float) -> Array[Player]:
	var out: Array[Player] = []
	if proxy_mode or cleared_flag or not is_inside_tree():
		return out
	var tree := get_tree()
	if tree == null:
		return out
	var r2 := radius * radius
	for node in tree.get_nodes_in_group(&"player"):
		if node is Player:
			var p := node as Player
			if is_instance_valid(p) and not p.is_queued_for_deletion() and p.state != Player.DEAD \
					and p.global_position.distance_squared_to(global_position) <= r2:
				out.append(p)
	return out


func _build_visuals() -> void:
	pass


func _tick_live(_dt: float) -> void:
	pass


func _on_shot(_mat: int, _st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	pass


func _siphon_payload() -> Dictionary:
	return {}
