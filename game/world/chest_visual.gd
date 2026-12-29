class_name ChestVisual
## Builds normalized, cel-safe low-poly treasure chests from the imported FBX models (`ChestV1/V2/V3.fbx`),
## handling tier palettes, hinged lids (`_Top`), locks (`_Lock`), loot (`_Loot`), popped relic emblems, and
## distant static proxies. Every opaque material keeps `roughness = 0.85` (below `leaf_seed.glsl`'s 0.91 mask).

const CHEST_V1 := preload("res://game/world/chest/ChestV1.fbx")
const CHEST_V2 := preload("res://game/world/chest/ChestV2.fbx")
const CHEST_V3 := preload("res://game/world/chest/ChestV3.fbx")
const PALETTE_TEX := preload("res://game/world/chest/PolyPack_Main1.png")

const PROXY_RANGE := 110.0 ## m visible chests stay readable across bays (zero proxies for buried chests)
const PROXY_FADE_MARGIN := 20.0
const GLINT_RANGE := 18.0 ## m close-range subtle sparkle for Rare chests (no sky pillar)
const OPEN_ANGLE := -1.885 ## rad (-108 deg around +X swings the +Z lid front cleanly up and back)
const CEL_ROUGHNESS := 0.85 ## strictly < 0.91 so CelEffect leaf_seed.glsl never treats chests as foliage

const TIER_TINT := {
	&"common": Color(1.0, 0.98, 0.94),
	&"uncommon": Color(0.76, 1.0, 0.84),
	&"rare": Color(1.0, 0.92, 0.70),
	&"chaotic": Color(0.54, 0.42, 0.68),
	&"starter": Color(1.0, 0.56, 0.48),
}


## Builds a chest visual tree for `relic`. Returns `{root, lid_hinge, lock, loot, emblem, glint, closed_angle, open_angle, emblem_rest_y, emblem_pop_y, collider_size}`.
static func build(relic: Relic, proxy_only := false) -> Dictionary:
	var root := Node3D.new()
	root.name = &"ChestVisual"

	var style := _style_for(relic)
	var scene: PackedScene = _scene_for(style)
	var inst := scene.instantiate() as Node3D
	inst.name = &"Model"

	var uniform_scale := 1.25 if scene == CHEST_V3 else 1.35
	var center_offset := _base_center_xz(inst)
	inst.scale = Vector3.ONE * uniform_scale
	inst.position = Vector3(-center_offset.x * uniform_scale, 0.0, -center_offset.y * uniform_scale)
	root.add_child(inst)

	var lid := _find_suffix(inst, "_Top") as Node3D
	var lock := _find_suffix(inst, "_Lock") as Node3D
	var loot := _find_suffix(inst, "_Loot") as Node3D
	if loot != null:
		loot.visible = false

	var body_mat := _make_material(TIER_TINT.get(style, Color.WHITE), Color.BLACK, 0.0)
	var accent_mat := body_mat
	if style == &"chaotic":
		accent_mat = _make_material(Color(0.72, 0.34, 0.88), Color(0.70, 0.20, 0.88), 0.85)
	elif style == &"starter":
		accent_mat = _make_material(Color(1.0, 0.42, 0.30), Color(0.95, 0.30, 0.18), 0.35)

	_apply_materials(inst, body_mat, accent_mat, lock, proxy_only)

	var emblem: Node3D = null
	var glint: GPUParticles3D = null
	var rest_y := 0.55 if scene == CHEST_V3 else 0.42
	var pop_y := 1.30 if scene == CHEST_V3 else 1.12
	if not proxy_only:
		var color: Color = relic.color() if relic != null else Color.WHITE
		emblem = _make_emblem(color)
		emblem.position = Vector3(0.0, rest_y, 0.0)
		emblem.visible = false
		root.add_child(emblem)
		if style == &"rare":
			glint = _make_rare_glint(rest_y + 0.32)
			root.add_child(glint)

	var collider_size := Vector3(1.00, 0.66, 0.71)
	if scene == CHEST_V2:
		collider_size = Vector3(1.00, 0.72, 0.69)
	elif scene == CHEST_V3:
		collider_size = Vector3(0.95, 0.86, 0.61)

	return {
		"root": root,
		"lid_hinge": lid,
		"lock": lock,
		"loot": loot,
		"emblem": emblem,
		"glint": glint,
		"closed_angle": 0.0,
		"open_angle": OPEN_ANGLE,
		"emblem_rest_y": rest_y,
		"emblem_pop_y": pop_y,
		"collider_size": collider_size,
	}


static func _style_for(relic: Relic) -> StringName:
	if relic == null:
		return &"common"
	if relic.id() == &"bloody_burn":
		return &"starter"
	var t := relic.tier()
	return t if TIER_TINT.has(t) else &"common"


static func _scene_for(style: StringName) -> PackedScene:
	match style:
		&"uncommon", &"starter":
			return CHEST_V2
		&"rare", &"chaotic":
			return CHEST_V3
		_:
			return CHEST_V1


static func _base_center_xz(inst: Node3D) -> Vector2:
	for child in inst.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var a := mi.mesh.get_aabb()
				var c := a.get_center()
				return Vector2(c.x, c.z)
	return Vector2(0.37, 0.22)


static func _find_suffix(node: Node, suffix: String) -> Node:
	if String(node.name).ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find_suffix(child, suffix)
		if found != null:
			return found
	return null


static func _make_material(tint: Color, emission_color: Color, emission_energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = PALETTE_TEX
	mat.albedo_color = tint
	mat.roughness = CEL_ROUGHNESS
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission_color
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _apply_materials(node: Node, body_mat: StandardMaterial3D, accent_mat: StandardMaterial3D,
		lock_node: Node, proxy_only: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.material_override = accent_mat if node == lock_node else body_mat
		if proxy_only:
			mi.visibility_range_end = PROXY_RANGE
			mi.visibility_range_end_margin = PROXY_FADE_MARGIN
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in node.get_children():
		_apply_materials(child, body_mat, accent_mat, lock_node, proxy_only)


static func _make_emblem(color: Color) -> Node3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = &"RelicEmblem"
	var sphere := SphereMesh.new()
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.radius = 0.16
	sphere.height = 0.34
	mesh_inst.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = CEL_ROUGHNESS
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.55
	mesh_inst.material_override = mat
	return mesh_inst


static func _make_rare_glint(y: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = &"RareGlint"
	p.position = Vector3(0.0, y, 0.0)
	p.amount = 6
	p.lifetime = 1.4
	p.visibility_range_end = GLINT_RANGE
	p.visibility_range_end_margin = 4.0
	p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(0.45, 0.25, 0.35)
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 30.0
	proc.initial_velocity_min = 0.15
	proc.initial_velocity_max = 0.35
	proc.gravity = Vector3.ZERO
	proc.scale_min = 0.7
	proc.scale_max = 1.2
	p.process_material = proc
	var dot := SphereMesh.new()
	dot.radius = 0.035
	dot.height = 0.07
	dot.radial_segments = 4
	dot.rings = 2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.95, 0.65)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.90, 0.45)
	mat.emission_energy_multiplier = 1.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = mat
	p.draw_pass_1 = dot
	return p
