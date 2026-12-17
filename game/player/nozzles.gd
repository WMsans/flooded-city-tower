class_name Nozzles
## Nozzle definitions and delivery helpers for the Siphon-Sprayer.

const ALL: Array[StringName] = [&"stream", &"wide_coat", &"mortar", &"jet"]
const WIDE_COAT_RANGE := 3.0
const WIDE_COAT_DEPTH := 0.3
const WIDE_COAT_PULSE := 14 ## units a chamber must hold to fire it: the most one pulse can paint, half its ball (7.1 m3)

const DEFS := {
	&"stream": {"cost": 1, "cooldown": 0.08, "speed": 26.0, "gravity": 14.0, "radius": 0.5, "recoil": 0.6, "delivery": &"shot"},
	&"wide_coat": {"cost": 1, "cooldown": 0.12, "speed": 0.0, "gravity": 0.0, "radius": 1.5, "recoil": 0.2, "delivery": &"cone"},
	&"mortar": {"cost": 4, "cooldown": 0.6, "speed": 14.0, "gravity": 18.0, "radius": 1.1, "recoil": 1.5, "delivery": &"glob"},
	&"jet": {"cost": 1, "cooldown": 0.03, "speed": 45.0, "gravity": 4.0, "radius": 0.35, "recoil": 2.2, "delivery": &"beam"},
}


## Returns a copy of nozzle `n`'s parameter dictionary, or an empty dictionary if unknown.
static func def(n: StringName) -> Dictionary:
	return (DEFS[n] as Dictionary).duplicate() if DEFS.has(n) else {}


## Returns the shot direction for `delivery` along `aim_basis`.
static func aim_dir(aim_basis: Basis, delivery: StringName, rng: RandomNumberGenerator, spread: float) -> Vector3:
	var dir := -aim_basis.z.normalized()
	if delivery == &"shot" and spread > 0.0:
		dir = (dir + aim_basis.x * rng.randf_range(-spread, spread) + aim_basis.y * rng.randf_range(-spread, spread)).normalized()
	return dir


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
		var frag := city.bodies.fragment_of(frag_hit.collider)
		if frag != null:
			if mat != Mat.WATER:
				painted = float(frag.paint_sphere(frag_hit.position, radius, mat, WIDE_COAT_DEPTH).get("volume", 0.0))
			stamp_fn.call(frag_hit.position, mat, state, radius)
	elif not terrain.is_empty():
		if mat != Mat.WATER:
			painted = float(city.world.paint_sphere(terrain.position, radius, mat, WIDE_COAT_DEPTH).get("volume", 0.0))
		stamp_fn.call(terrain.position, mat, state, radius)

	var ball := SphereShape3D.new()
	ball.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), origin + dir * (WIDE_COAT_RANGE * 0.5))
	q.collision_mask = 2 | 4
	q.exclude = exclude
	var max_reach := minf(minf(d_terr, d_frag) + 0.35, WIDE_COAT_RANGE)
	var seen := {}
	for hit in Steam.rigid_hits(space, q, true):
		var body := hit.collider as Node3D
		if body == null or seen.has(body) or body.is_queued_for_deletion():
			continue
		if body is Mutant and (body as Mutant).mode == Mutant.DEAD:
			continue
		seen[body] = true
		var to := body.global_position - origin
		var along := to.dot(dir)
		if along <= 0.0 or along > max_reach:
			continue
		var lateral := (to - dir * along).length()
		if lateral > maxf(0.45, radius * (along / WIDE_COAT_RANGE)):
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
