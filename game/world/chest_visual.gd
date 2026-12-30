class_name ChestVisual
extends Node3D
## Scene-authored relic chest visual: one scene per imported FBX (`game/world/chest/ChestV1/V2/V3.tscn`)
## bakes the scaled model, tier palette materials, rare-chest `RareGlint` particles, and per-model numbers
## (`emblem_rest_y`, `emblem_pop_y`, `collider_size`). Runtime picks the scene for the relic's tier, applies
## the tier palette to the authored materials, and exposes lid/lock/loot/glint handles + proxy visibility.
## Every opaque material keeps `roughness = 0.85` (below `leaf_seed.glsl`'s 0.91 mask).

const CHEST_COMMON := preload("res://game/world/chest/ChestV1.tscn")
const CHEST_UNCOMMON := preload("res://game/world/chest/ChestV2.tscn")
const CHEST_RARE := preload("res://game/world/chest/ChestV3.tscn")

const PROXY_RANGE := 110.0 ## m visible chests stay readable across bays (zero proxies for buried chests)
const PROXY_FADE_MARGIN := 20.0
const OPEN_ANGLE := -1.885 ## rad (-108 deg around +X swings the +Z lid front cleanly up and back)

const TIER_TINT := {
	&"common": Color(1.0, 0.98, 0.94),
	&"uncommon": Color(0.76, 1.0, 0.84),
	&"rare": Color(1.0, 0.92, 0.70),
	&"chaotic": Color(0.54, 0.42, 0.68),
	&"starter": Color(1.0, 0.56, 0.48),
}

@export var emblem_rest_y := 0.42
@export var emblem_pop_y := 1.12
@export var collider_size := Vector3(1.00, 0.66, 0.71)

var style: StringName = &"common"
var lid_hinge: Node3D
var lock: Node3D
var loot: Node3D
var glint: GPUParticles3D


## Instantiates the chest scene for `relic`'s tier and applies the tier palette/visibility.
static func build(relic: Relic, proxy_only := false) -> ChestVisual:
	var style_name := _style_for(relic)
	var visual := _scene_for(style_name).instantiate() as ChestVisual
	visual.style = style_name
	visual._dress(proxy_only)
	return visual


static func _style_for(relic: Relic) -> StringName:
	if relic == null:
		return &"common"
	if relic.id() == &"bloody_burn":
		return &"starter"
	var t := relic.tier()
	return t if TIER_TINT.has(t) else &"common"


static func _scene_for(style_name: StringName) -> PackedScene:
	match style_name:
		&"uncommon", &"starter":
			return CHEST_UNCOMMON
		&"rare", &"chaotic":
			return CHEST_RARE
		_:
			return CHEST_COMMON


func _dress(proxy_only: bool) -> void:
	var model := get_node_or_null(^"Model")
	lid_hinge = _find_suffix(model, "_Top") as Node3D
	lock = _find_suffix(model, "_Lock") as Node3D
	loot = _find_suffix(model, "_Loot") as Node3D
	_apply_style_materials(model, style)
	glint = get_node_or_null(^"RareGlint") as GPUParticles3D
	if proxy_only:
		_apply_proxy_visibility(model)
	if glint != null and (proxy_only or style != &"rare"):
		glint.visible = false
		glint.emitting = false


static func _find_suffix(node: Node, suffix: String) -> Node:
	if node == null:
		return null
	if String(node.name).ends_with(suffix):
		return node
	for child in node.get_children():
		var found := _find_suffix(child, suffix)
		if found != null:
			return found
	return null


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)


static func _apply_proxy_visibility(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.visibility_range_end = PROXY_RANGE
		mi.visibility_range_end_margin = PROXY_FADE_MARGIN
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in node.get_children():
		_apply_proxy_visibility(child)


func _apply_style_materials(model: Node, style_name: StringName) -> void:
	var tint: Color = TIER_TINT.get(style_name, Color.WHITE)
	var accent_color := tint
	var accent_emission := Color.BLACK
	var accent_energy := 0.0
	if style_name == &"chaotic":
		accent_color = Color(0.72, 0.34, 0.88)
		accent_emission = Color(0.70, 0.20, 0.88)
		accent_energy = 0.85
	elif style_name == &"starter":
		accent_color = Color(1.0, 0.42, 0.30)
		accent_emission = Color(0.95, 0.30, 0.18)
		accent_energy = 0.35
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	var body_mat: StandardMaterial3D = null
	var accent_mat: StandardMaterial3D = null
	for mi in meshes:
		var authored := mi.material_override as StandardMaterial3D
		if authored == null:
			continue
		if mi == lock and accent_energy > 0.0:
			if accent_mat == null:
				accent_mat = authored.duplicate() as StandardMaterial3D
				accent_mat.albedo_color = accent_color
				accent_mat.emission_enabled = true
				accent_mat.emission = accent_emission
				accent_mat.emission_energy_multiplier = accent_energy
			mi.material_override = accent_mat
			continue
		if body_mat == null:
			body_mat = authored.duplicate() as StandardMaterial3D
			body_mat.albedo_color = tint
			body_mat.emission_enabled = false
		mi.material_override = body_mat
