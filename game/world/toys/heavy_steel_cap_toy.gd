class_name HeavySteelCapToy
extends ToyProp
## Heavy magnetic 2.6 x 0.35 x 2.6 m riveted steel slab. Not hand-carryable; move with Magnet or blasts.
## High-speed impacts shatter Glass/Ice roofs via VoxelWorld.impact() and crush overlapping ThornVinesHazards.

const SLAB_SIZE := Vector3(2.6, 0.35, 2.6)
const MODEL := preload("res://game/world/models/metal_block.glb")
const IMPACT_SPEED := 5.0
const IMPACT_COOLDOWN := 0.25
const THORN_PAD := Vector3(0.2, 0.85, 0.2)

var _impact_cd := 0.0
var _rig_built := false


func _init() -> void:
	toy_mass = 120.0
	carryable = false
	magnetic = true
	max_scoops = 0
	buoyant = false


func _ready() -> void:
	_build_rig()
	super._ready()


func _build_rig() -> void:
	if _rig_built:
		return
	_rig_built = true

	var col := CollisionShape3D.new()
	col.name = &"BodyShape"
	var box := BoxShape3D.new()
	box.size = SLAB_SIZE
	col.shape = box
	col.position = Vector3(0.0, SLAB_SIZE.y * 0.5, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = &"Visual"
	add_child(visual_root)

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.28, 0.32, 0.37)
	steel_mat.roughness = 0.62

	var rivet_mat := StandardMaterial3D.new()
	rivet_mat.albedo_color = Color(0.45, 0.49, 0.54)
	rivet_mat.roughness = 0.52

	var warn_mat := StandardMaterial3D.new()
	warn_mat.albedo_color = Color(0.88, 0.66, 0.14)
	warn_mat.roughness = 0.58

	var plate := PropModel.make(MODEL, SLAB_SIZE)
	PropModel.paint(plate, steel_mat.albedo_color)
	visual_root.add_child(plate)

	# Corner hazard plates
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := _make_box(Vector3(0.32, 0.06, 0.32), warn_mat)
			corner.position = Vector3(sx * (SLAB_SIZE.x * 0.5 - 0.16), SLAB_SIZE.y + 0.03, sz * (SLAB_SIZE.z * 0.5 - 0.16))
			visual_root.add_child(corner)

	# Central lifting ring (telegraphs magnetic crane plate)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.22
	torus.rings = 12
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = rivet_mat
	ring.position = Vector3(0.0, SLAB_SIZE.y + 0.08, 0.0)
	visual_root.add_child(ring)

	vfx_root = Node3D.new()
	vfx_root.name = &"Vfx"
	add_child(vfx_root)


func _tick_live(dt: float) -> void:
	if _impact_cd > 0.0:
		_impact_cd = maxf(0.0, _impact_cd - dt)


func _on_impact_collision(speed: float) -> void:
	if speed <= IMPACT_SPEED or _impact_cd > 0.0:
		return
	_impact_cd = IMPACT_COOLDOWN
	var impact_pos := global_position + Vector3.DOWN * (SLAB_SIZE.y * 0.1)
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	if state != null and state.get_contact_count() > 0:
		impact_pos = state.get_contact_collider_position(0)
	if is_instance_valid(city) and is_instance_valid(city.world):
		city.world.impact(impact_pos, mass * speed)
	_clear_overlapping_thorns()


func _clear_overlapping_thorns() -> void:
	if not is_inside_tree():
		return
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return
	var shape := BoxShape3D.new()
	shape.size = SLAB_SIZE + THORN_PAD
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(global_basis.orthonormalized(), global_position + global_basis.y * (SLAB_SIZE.y * 0.5))
	q.collision_mask = HAZARD_HIT_LAYER
	var seen := {}
	for hit in w3d.direct_space_state.intersect_shape(q, 16):
		var col: Object = hit.collider
		if not (col is Node):
			continue
		var hazard := (col as Node).get_parent()
		if hazard == null or seen.has(hazard) or hazard.is_queued_for_deletion():
			continue
		seen[hazard] = true
		# Duck-type ThornVinesHazard without a ToyProp <-> WorldHazard class_name cycle.
		if hazard.get(&"brittle") != null and hazard.get(&"ignited") != null and hazard.has_method(&"mark_cleared"):
			hazard.call(&"mark_cleared")


static func _make_box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	return mi
