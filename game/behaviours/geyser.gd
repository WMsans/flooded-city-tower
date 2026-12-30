class_name Geyser
extends Node3D
## Fire meeting water: a column of steam that launches players skyward, throws loose things up, and wets players and
## walls inside it without scalding.

const RADIUS := 2.5 ## metres across the column from its centre
const HEIGHT := 14.0 ## metres tall above the eruption point
const LIFE := 2.5 ## seconds the geyser stays active
const LIFT := 25.9 ## m/s upward speed for a player (apex ~14 m at GRAVITY = 24), once per geyser
const RIGID_LIFT := 5.0 ## m/s upward speed scale for loose rigid bodies (impulse capped at 400)
const BODY_HEIGHT := 1.8 ## player capsule height for vertical overlap with the column
const EMIT_STOP_BEFORE_END := 0.55 ## seconds before LIFE to stop emitting so steam dissipates softly
const SPOT_COOLDOWN := 0.8 ## seconds before the same spot can erupt again
const SPOT_RADIUS := 2.5 ## metres within which an eruption counts as the same spot

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const TEX_BILLOW_SOFT := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const TEX_WISP_B := preload("res://game/look/atmosphere/textures/wisp_noise_b.png")
const TEX_CURL := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

static var _steam_ramp: GradientTexture1D
static var _steam_scale: CurveTexture
static var _recent: Array[Dictionary] = []

var city: CityWorld
var strength := 1.0

var _age := 0.0
var _hit_players := {}
var _hit_bodies := {}
var _body_query: PhysicsShapeQueryParameters3D
var _particles: GPUParticles3D


func _ready() -> void:
	_build_column_particles()
	if is_instance_valid(city) and is_instance_valid(city.world):
		var center := global_position + Vector3(0.0, HEIGHT * 0.5 - 0.25, 0.0)
		var half := Vector3(RADIUS, HEIGHT * 0.5 + 0.25, RADIUS)
		city.world.add_element_box(Transform3D(Basis(), center), half, {"wetness": 1.0}, LIFE, 1.5 * strength)
	_body_query = PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RADIUS
	cyl.height = HEIGHT
	_body_query.shape = cyl
	_body_query.transform = Transform3D(Basis(), global_position + Vector3(0.0, HEIGHT * 0.5, 0.0))
	_body_query.collision_mask = 1 | 4


func _physics_process(dt: float) -> void:
	if not is_instance_valid(city) or not is_instance_valid(city.world):
		queue_free()
		return
	_age += dt
	if _particles != null and _particles.emitting and _age >= LIFE - EMIT_STOP_BEFORE_END:
		_particles.emitting = false
	if _age >= LIFE:
		queue_free()
		return
	_affect_players()
	_affect_bodies()


## Clears per-spot eruption cooldowns on a run reset.
static func reset_cooldowns() -> void:
	_recent.clear()


## Starts a steam geyser at `at`, throttled by Budget and per-spot cooldown.
static func erupt(city: CityWorld, at: Vector3, strength := 1.0) -> void:
	if not is_instance_valid(city) or strength <= 0.0:
		return
	var now := Time.get_ticks_msec() * 0.001
	var write := 0
	for i in _recent.size():
		if float(_recent[i].until) > now:
			_recent[write] = _recent[i]
			write += 1
	_recent.resize(write)
	for entry in _recent:
		var pos: Vector3 = entry.pos
		if pos.distance_to(at) <= SPOT_RADIUS:
			return
	_recent.append({"pos": at, "until": now + SPOT_COOLDOWN})
	Budget.ask(&"steam", _erupt.bind(city, at, clampf(strength, 0.0, 1.0)))


static func _erupt(city: CityWorld, at: Vector3, strength: float) -> void:
	if not is_instance_valid(city) or not city.is_inside_tree():
		return
	var g := Geyser.new()
	g.city = city
	g.strength = strength
	g.position = city.to_local(at)
	city.add_child(g)


func _affect_players() -> void:
	var lift := LIFT * sqrt(strength)
	for node in city.get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD or (p.city != null and p.city != city):
			continue
		var pid := p.get_instance_id()
		if _hit_players.has(pid) or not _in_column(p.global_position):
			continue
		_hit_players[pid] = true
		if p.chem != null:
			p.chem.add(&"wet", 0.8 * strength)
		p.release_climb()
		p.peak_y = p.global_position.y
		p.velocity.y = maxf(p.velocity.y, lift)
		p.bounced.emit(&"steam")


func _affect_bodies() -> void:
	for hit in rigid_hits(city.get_world_3d().direct_space_state, _body_query):
		var b := hit.collider as RigidBody3D
		if b == null or b.freeze:
			continue
		var bid := b.get_instance_id()
		if _hit_bodies.has(bid):
			continue
		_hit_bodies[bid] = true
		var horiz := Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
		var near := 1.0 - clampf(horiz / RADIUS, 0.0, 1.0)
		b.sleeping = false
		b.apply_central_impulse(Vector3.UP * minf(b.mass * RIGID_LIFT, 400.0) * near * strength)


func _in_column(feet: Vector3) -> bool:
	var horiz := Vector2(feet.x - global_position.x, feet.z - global_position.z).length()
	if horiz > RADIUS:
		return false
	return feet.y + BODY_HEIGHT >= global_position.y and feet.y <= global_position.y + HEIGHT


func _build_column_particles() -> void:
	if DisplayServer.get_name() == "headless":
		return

	var base_col := Color(0.76, 0.84, 0.90)
	var lit_col := Color(0.96, 0.98, 1.0)
	var rim_col := Color(1.0, 0.98, 0.94)
	var flood_y := -1000000.0
	if is_instance_valid(city):
		if city.flood != null:
			flood_y = city.flood.level - 0.1
		var parent := city.get_parent()
		var atmo := parent.get_node_or_null(^"Atmosphere") as AtmosphereDirector if parent != null else null
		if atmo != null and atmo.state != null:
			var s := atmo.state
			var sun_up := clampf(s.sun_dir.y * 2.5 + 0.18, 0.0, 1.0)
			var daylight := clampf(s.ambient_energy * 0.42 + s.sun_energy * 0.45 * sun_up, 0.14, 1.15)
			var day_tint := s.ambient_color.lerp(s.sun_color, sun_up * 0.55)
			base_col = base_col.lerp(day_tint, 0.25) * lerpf(0.32, 1.02, clampf(daylight, 0.0, 1.0))
			lit_col = lit_col.lerp(day_tint, 0.20) * lerpf(0.34, 1.04, clampf(daylight, 0.0, 1.0))
			rim_col = s.cloud0_rim.lerp(s.sun_color, 0.4 * sun_up) * clampf(daylight, 0.18, 1.15)

	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = 2
	mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	mat.set_shader_parameter(&"envelope_power", 1.40)
	mat.set_shader_parameter(&"noise_tex", TEX_BILLOW_SOFT)
	mat.set_shader_parameter(&"detail_tex", TEX_WISP_B)
	mat.set_shader_parameter(&"curl_tex", TEX_CURL)
	mat.set_shader_parameter(&"noise_scale", 1.50)
	mat.set_shader_parameter(&"scroll_speed", Vector2(0.02, -0.22))
	mat.set_shader_parameter(&"detail_scale", 1.15)
	mat.set_shader_parameter(&"detail_scroll", Vector2(-0.015, -0.14))
	mat.set_shader_parameter(&"curl_scroll", Vector2(0.02, -0.09))
	mat.set_shader_parameter(&"warp_strength", 0.11)
	mat.set_shader_parameter(&"base_color", base_col)
	mat.set_shader_parameter(&"lit_color", lit_col)
	mat.set_shader_parameter(&"rim_color", rim_col)
	mat.set_shader_parameter(&"rim_strength", 0.24)
	mat.set_shader_parameter(&"sun_lit_weight", 0.60)
	mat.set_shader_parameter(&"backscatter_strength", 0.26)
	mat.set_shader_parameter(&"opacity", 0.76)
	mat.set_shader_parameter(&"use_instance_custom", 0.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"erode_amount", 0.02)
	mat.set_shader_parameter(&"erode_strength", 0.36)
	mat.set_shader_parameter(&"erode_softness", 0.38)
	mat.set_shader_parameter(&"soft_fade_dist", 1.8)
	mat.set_shader_parameter(&"near_fade_start", 0.5)
	mat.set_shader_parameter(&"near_fade_end", 1.8)
	mat.set_shader_parameter(&"flood_y", flood_y)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(RADIUS * 0.42, 0.3, RADIUS * 0.42)
	proc.direction = Vector3.UP
	proc.spread = 11.0
	proc.gravity = Vector3(0.0, 0.6, 0.0)
	proc.damping_min = 0.6
	proc.damping_max = 1.2
	proc.initial_velocity_min = HEIGHT / 1.35
	proc.initial_velocity_max = HEIGHT / 0.95
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.scale_min = 1.1
	proc.scale_max = 1.65
	proc.scale_curve = _get_steam_scale()
	proc.color_ramp = _get_steam_ramp()
	proc.turbulence_enabled = true
	proc.turbulence_noise_strength = 0.75
	proc.turbulence_noise_scale = 2.4

	var particles := GPUParticles3D.new()
	particles.name = &"SteamColumn"
	particles.amount = 60
	particles.lifetime = 1.25
	particles.local_coords = false
	particles.process_material = proc
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-RADIUS * 3.0, -1.0, -RADIUS * 3.0), Vector3(RADIUS * 6.0, HEIGHT + 8.0, RADIUS * 6.0))
	particles.emitting = true
	_particles = particles
	add_child(particles)


static func _get_steam_ramp() -> GradientTexture1D:
	if _steam_ramp == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
		g.add_point(0.12, Color(1.0, 1.0, 1.0, 1.0))
		g.add_point(0.65, Color(0.98, 0.99, 1.0, 0.82))
		g.set_color(g.get_point_count() - 1, Color(0.96, 0.98, 1.0, 0.0))
		_steam_ramp = GradientTexture1D.new()
		_steam_ramp.gradient = g
	return _steam_ramp


static func _get_steam_scale() -> CurveTexture:
	if _steam_scale == null:
		var c := Curve.new()
		c.min_value = 0.0
		c.max_value = 3.8
		c.add_point(Vector2(0.0, 1.2))
		c.add_point(Vector2(0.45, 2.4))
		c.add_point(Vector2(1.0, 3.6))
		_steam_scale = CurveTexture.new()
		_steam_scale.curve = c
	return _steam_scale


## The rigid bodies (and optionally CharacterBody3Ds) a shape query touches. A query returns 64 hits at most, and dense
## terrain alone can fill them, so non-matching hits are excluded and the query asked again.
static func rigid_hits(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, characters := false) -> Array:
	var out := []
	var skip: Array[RID] = query.exclude.duplicate()
	for attempt in 8:
		query.exclude = skip
		var hits := space.intersect_shape(query, 64)
		var again := false
		for hit in hits:
			if hit.collider is RigidBody3D or (characters and hit.collider is CharacterBody3D):
				out.append(hit)
			elif not skip.has(hit.rid):
				skip.append(hit.rid)
				again = true
		if hits.size() < 64 or not again:
			break
	return out
