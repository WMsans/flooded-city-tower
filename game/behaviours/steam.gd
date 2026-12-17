class_name Steam
## Fire meeting water: a burst of steam that throws light things up and scalds whatever stands in it.

const REACH := 2.0 ## metres
const LIFT := 5.0 ## m/s it may give a body at most, straight up
const SCALD := 4.0 ## damage, at the middle, to a player or a climber


static func burst(city: CityWorld, at: Vector3, strength := 1.0) -> void:
	Budget.ask(&"steam", _burst.bind(city, at, clampf(strength, 0.0, 1.0)))


static func _burst(city: CityWorld, at: Vector3, strength: float) -> void:
	if not is_instance_valid(city):
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = REACH
	q.shape = ball
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = 1 | 4
	var seen := {}
	for hit in rigid_hits(city.get_world_3d().direct_space_state, q):
		var b := hit.collider as RigidBody3D
		if seen.has(b) or b.freeze:
			continue
		seen[b] = true
		var near := 1.0 - clampf(b.global_position.distance_to(at) / REACH, 0.0, 1.0)
		b.sleeping = false
		b.apply_central_impulse(Vector3.UP * minf(b.mass * LIFT, 400.0) * near * strength)
		if b is Climber:
			(b as Climber).hurt(SCALD * near * strength, &"steam")
	for p in city.get_tree().get_nodes_in_group(&"player"):
		var d: float = (p as Node3D).global_position.distance_to(at)
		if d < REACH:
			(p as Player).hurt(SCALD * (1.0 - d / REACH) * strength)
	city.world.add_element_sphere(at, REACH * 0.75, {"wetness": 1.0}, 0.3, 1.5) # an element pulls toward its value: aim high, briefly, so steam only ever wets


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
