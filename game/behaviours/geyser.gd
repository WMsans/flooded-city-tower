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

var city: CityWorld
var strength := 1.0

var _age := 0.0
var _hit_players := {}
var _hit_bodies := {}
var _body_query: PhysicsShapeQueryParameters3D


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
	if _age >= LIFE:
		queue_free()
		return
	_affect_players()
	_affect_bodies()


## Starts a steam geyser at `at`, throttled by Budget.
static func erupt(city: CityWorld, at: Vector3, strength := 1.0) -> void:
	if not is_instance_valid(city) or strength <= 0.0:
		return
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
		if p.state == Player.CLIMB:
			p.state = Player.WALK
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
	var particles := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.35
	mesh.height = 0.7
	mesh.radial_segments = 6
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	particles.mesh = mesh
	particles.amount = 36
	particles.lifetime = 1.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(RADIUS * 0.45, 0.25, RADIUS * 0.45)
	particles.direction = Vector3.UP
	particles.spread = 8.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = HEIGHT / 1.2
	particles.initial_velocity_max = HEIGHT / 0.9
	particles.emitting = true
	add_child(particles)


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
