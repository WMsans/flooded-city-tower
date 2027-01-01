class_name LavaPoolHazard
extends WorldHazard
## Anchored molten slag / lava pool. Unlimited high-heat siphon source; burns on contact, radiates heat
## even in daylight, ignites adjacent volatile toys, and quenches into walkable rock + geyser on water/frost.

const POOL_RADIUS := 1.6 ## 3.2 m wide disc
const ROCKS := preload("res://game/world/models/rocks.glb")
const CONTACT_HEIGHT := 0.8
const RADIANT_RADIUS := 4.5
const RIM_RADIUS := 2.2
const TICK_EVERY := 0.25 ## 4 Hz live update
const CONTACT_DPS := 18.0
const CONTACT_BURN := 0.6
const HEAT_RATE := 0.14 ## per second in radiant zone
const SCOOP_AMOUNT := 16
const QUENCH_RADIUS := 1.65
const QUENCH_HALF_HEIGHT := 0.45

const RIM_DIRS: Array[Vector3] = [
	Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
	Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071),
	Vector3(0.7071, 0, -0.7071), Vector3(-0.7071, 0, -0.7071),
]

var _tick_clock := 0.0
var _glow_light: OmniLight3D
var _vfx := {}
var _flicker_clock := 0.0


func _init() -> void:
	max_scoops = -1


func _build_visuals() -> void:
	# Glowing molten magma core disc
	var core := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = POOL_RADIUS
	disc.bottom_radius = POOL_RADIUS * 1.05
	disc.height = 0.22
	disc.radial_segments = 14
	core.mesh = disc
	core.material_override = ElementalVfx.make_surface_material(0)
	core.position = Vector3(0.0, 0.11, 0.0)
	visual_root.add_child(core)

	# Dark basalt crust rim chunks
	var rng := RandomNumberGenerator.new()
	rng.seed = 20481
	for i in 12:
		var ang := (float(i) / 12.0) * TAU + rng.randf_range(-0.15, 0.15)
		var size := Vector3(rng.randf_range(0.55, 0.95), rng.randf_range(0.3, 0.6), rng.randf_range(0.45, 0.72))
		var rock := "Rock_%d" % (i % 5 + 1)
		var chunk := PropModel.make(ROCKS, size, Basis.IDENTITY, func(n: String) -> String: return n if n == rock else "")
		PropModel.paint(chunk, Color(0.14, 0.11, 0.12))
		chunk.position = Vector3(cos(ang) * (POOL_RADIUS + 0.05), 0.0, sin(ang) * (POOL_RADIUS + 0.05))
		chunk.rotation = Vector3(rng.randf_range(-0.12, 0.12), -ang, rng.randf_range(-0.12, 0.12))
		visual_root.add_child(chunk)

	# Warm radiant light under Vfx so proxy mode suppresses it
	_glow_light = OmniLight3D.new()
	_glow_light.name = &"MagmaGlow"
	_glow_light.light_color = Color(1.0, 0.48, 0.14)
	_glow_light.light_energy = 2.6
	_glow_light.omni_range = 8.5
	_glow_light.shadow_enabled = false
	_glow_light.position = Vector3(0.0, 0.95, 0.0)
	vfx_root.add_child(_glow_light)

	# Colliders for HitBody (Layer 6) and SiphonArea (Layer 5)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = POOL_RADIUS
	cyl.height = 0.5
	col.shape = cyl
	col.position = Vector3(0.0, 0.25, 0.0)
	hit_body.add_child(col)

	if siphon_area != null:
		var s_col := CollisionShape3D.new()
		var s_cyl := CylinderShape3D.new()
		s_cyl.radius = POOL_RADIUS
		s_cyl.height = 0.65
		s_col.shape = s_cyl
		s_col.position = Vector3(0.0, 0.325, 0.0)
		siphon_area.add_child(s_col)


func _apply_mode() -> void:
	super._apply_mode()
	if proxy_mode or cleared_flag:
		return
	if _vfx.is_empty():
		_vfx = ElementalVfx.attach_fire_cluster(vfx_root, {"origin": Vector3(0.0, 0.24, 0.0), "radius": 1.35,
			"scale": 1.45, "soot_scale": 1.2, "flame_amount": 22, "ember_amount": 22, "soot_amount": 12})
	ElementalVfx.set_emitters(_vfx.emitters, true)


func _tick_live(dt: float) -> void:
	_flicker_clock += dt
	if _glow_light != null:
		_glow_light.light_energy = 2.6 + 0.2 * sin(_flicker_clock * 7.3) + 0.1 * sin(_flicker_clock * 17.9)
	_tick_clock -= dt
	if _tick_clock > 0.0:
		return
	var step := TICK_EVERY
	_tick_clock = TICK_EVERY

	for p in _players_within(RADIANT_RADIUS):
		var delta := p.global_position - global_position
		var dist_xz := Vector2(delta.x, delta.z).length()
		if dist_xz < POOL_RADIUS and absf(delta.y) < CONTACT_HEIGHT:
			p.hurt(CONTACT_DPS * step, Wounds.BURN)
			if p.chem != null:
				p.chem.add(&"burning", CONTACT_BURN)
		if p.exposure != null:
			p.exposure.heat = minf(p.exposure.heat + HEAT_RATE * step, 1.0)
			if p.exposure.has_method(&"hold_heat"):
				p.exposure.hold_heat(TICK_EVERY + 0.2)
			p.check_vitality()

	_ignite_nearby_toys()
	_heat_rim_seams()


func _ignite_nearby_toys() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"fuel_drum_toy"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if not node.has_method(&"ignite") or not (node is Node3D):
			continue
		if bool(node.get(&"depleted")) or bool(node.get(&"proxy_mode")):
			continue
		if (node as Node3D).global_position.distance_to(global_position) < RIM_RADIUS:
			node.call(&"ignite", 0.6)


func _heat_rim_seams() -> void:
	if not is_instance_valid(city.world):
		return
	var origin := global_position + Vector3.UP * 0.35
	for dir in RIM_DIRS:
		var hit := city.world.raycast(origin, dir, RIM_RADIUS)
		if hit.is_empty():
			continue
		var mat := int(hit.get("material", -1))
		if mat == Mat.GLASS or mat == Mat.CONCRETE:
			var hit_pos: Vector3 = hit.position
			city.world.add_element_sphere(hit_pos, 0.85, {"temperature": 550.0}, 0.8, 12.0)


func _on_shot(mat: int, st: Dictionary, _hit_pos: Vector3, _vel: Vector3, _splash: bool) -> void:
	var wetness := ToyProp.chem_field(st, &"wetness", 0.0)
	var frost := ToyProp.chem_field(st, &"frost", 0.0)
	var temp := ToyProp.chem_field(st, &"temperature", 20.0)
	if mat == Mat.WATER or wetness >= 0.5 or frost >= 0.4 or temp <= 0.0:
		if is_instance_valid(city.world):
			city.world.build_cylinder(Transform3D(Basis(), global_position + Vector3.UP * QUENCH_HALF_HEIGHT), QUENCH_RADIUS, QUENCH_HALF_HEIGHT, Mat.ROCK, true)
		Geyser.erupt(city, global_position + Vector3.UP * 0.6, 1.4)
		mark_cleared()


func _siphon_payload() -> Dictionary:
	return {
		"material": Mat.CHAR,
		"state": {"temperature": 800.0, "fire_strength": 1.0},
		"amount": SCOOP_AMOUNT,
	}
