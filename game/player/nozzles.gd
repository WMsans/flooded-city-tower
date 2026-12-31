class_name Nozzles
## Delivery and surface-painting helpers for the Siphon-Sprayer's shots.

const WIDE_COAT_RANGE := 3.0
const WIDE_COAT_DEPTH := 0.3
const WIDE_COAT_PULSE := 14 ## units a base-size cone paints at most (half its ball, 7.1 m3); a bigger cone paints and pays more


## Returns the shot direction for `trajectory` along `aim_basis`.
static func aim_dir(aim_basis: Basis, trajectory: StringName, rng: RandomNumberGenerator, spread: float) -> Vector3:
	var dir := -aim_basis.z.normalized()
	if trajectory == &"stream" and spread > 0.0:
		dir = (dir + aim_basis.x * rng.randf_range(-spread, spread) + aim_basis.y * rng.randf_range(-spread, spread)).normalized()
	return dir


## Paints a thin veneer shell of `radius` at `hit` on terrain or a fragment. Returns the m3 painted.
static func paint_surface(city: CityWorld, hit: Dictionary, radius: float, mat: int, state: Dictionary,
		stamp_fn: Callable) -> float:
	var painted := 0.0
	var col: Object = hit.collider
	if col == city.world:
		if mat != Mat.WATER:
			painted = float(city.world.paint_sphere(hit.position, radius, mat, WIDE_COAT_DEPTH).get("volume", 0.0))
		stamp_fn.call(hit.position, mat, state, radius)
	elif col is RigidBody3D:
		var frag := city.bodies.fragment_of(col)
		if frag != null:
			if mat != Mat.WATER:
				painted = float(frag.paint_sphere(hit.position, radius, mat, WIDE_COAT_DEPTH).get("volume", 0.0))
			stamp_fn.call(hit.position, mat, state, radius)
	return painted


## Delivers a Wide Coat cone within WIDE_COAT_RANGE: paints terrain/fragments, applies carried state only to bodies,
## and leaves what a liquid leaves on open water. Returns the m3 it painted.
static func deliver_cone(city: CityWorld, space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		exclude: Array[RID], radius: float, mat: int, state: Dictionary, stamp_fn: Callable, chem_fn: Callable) -> float:
	var painted := 0.0
	var terrain := _cone_nearest(origin, dir, func(d: Vector3) -> Dictionary: return city.world.raycast(origin, d, WIDE_COAT_RANGE))
	var frag_hit := _cone_nearest(origin, dir, func(d: Vector3) -> Dictionary: return _cast_fragment(city, space, origin, origin + d * WIDE_COAT_RANGE, exclude))
	var d_terr := origin.distance_to(terrain.position) if not terrain.is_empty() else INF
	var d_frag := origin.distance_to(frag_hit.position) if not frag_hit.is_empty() else INF

	if dir.y < -0.0001:
		var d_water := (city.flood.level - origin.y) / dir.y
		# a deck riding awash just past the water is not open water
		if d_water >= 0.0 and d_water <= WIDE_COAT_RANGE and d_water < d_terr and d_water + SiphonSprayer.AWASH_REACH < d_frag:
			city.hazards.add(origin + dir * d_water, mat, state)

	if d_frag <= d_terr and not frag_hit.is_empty():
		painted = paint_surface(city, frag_hit, radius, mat, state, stamp_fn)
	elif not terrain.is_empty():
		painted = paint_surface(city, {"collider": city.world, "position": terrain.position}, radius, mat, state, stamp_fn)

	var ball := SphereShape3D.new()
	ball.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), origin + dir * (WIDE_COAT_RANGE * 0.5))
	q.collision_mask = 2 | 4
	q.exclude = exclude
	var max_reach := minf(minf(d_terr, d_frag) + 0.35, WIDE_COAT_RANGE)
	var seen := {}
	for hit in Geyser.rigid_hits(space, q, true):
		var body := hit.collider as Node3D
		if body == null or seen.has(body) or body.is_queued_for_deletion():
			continue
		seen[body] = true
		var to := body.global_position - origin
		var along := to.dot(dir)
		if along <= 0.0 or along > max_reach:
			continue
		var lateral := (to - dir * along).length()
		if lateral > maxf(0.45, radius * (along / WIDE_COAT_RANGE)):
			continue
		if body is ToyProp:
			(body as ToyProp).receive_shot(mat, state, body.global_position, -dir, Vector3.ZERO, true)
			continue
		var chem := body.get(&"chem") as ChemBody
		if chem != null:
			chem_fn.call(chem, mat, state)
	return painted


static func _cone_nearest(origin: Vector3, dir: Vector3, ray_fn: Callable) -> Dictionary:
	var best: Dictionary = ray_fn.call(dir)
	if not best.is_empty():
		return best
	var best_d := INF
	for probe in _cone_probes(dir):
		var hit: Dictionary = ray_fn.call(probe)
		if not hit.is_empty():
			var d := origin.distance_to(hit.position)
			if d < best_d:
				best_d = d
				best = hit
	return best


static func _cone_probes(dir: Vector3) -> Array[Vector3]:
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var side := dir.cross(up).normalized()
	var ortho := side.cross(dir).normalized()
	var tilt := 0.28
	return [
		(dir + side * tilt).normalized(),
		(dir - side * tilt).normalized(),
		(dir + ortho * tilt).normalized(),
		(dir - ortho * tilt).normalized(),
	]


static func _cast_fragment(city: CityWorld, space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, base_exclude: Array[RID]) -> Dictionary:
	var skip := base_exclude.duplicate()
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = skip
	for attempt in 8:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col: Object = hit.collider
		if col != city.world and not (col is Node and (col as Node).is_queued_for_deletion()) and city.bodies.fragment_of(col) != null:
			return hit
		var rid: RID = hit.get("rid", RID())
		if not rid.is_valid():
			return {}
		skip.append(rid)
		q.exclude = skip
	return {}
