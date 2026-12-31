class_name Surface
## What a body touches at a point: the material there and its state, from the part's own voxels or the terrain's.

const NEAR := 0.3 ## metres around the point that are looked at: the point itself is on the surface, between cells
const AXES: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]


## {material (-1 when unknown), wetness, frost, oil, burning, charge, temperature, part (the body touched, or null)}.
## `collider` and `shape` as a collision reports them; null for terrain or for "whatever is at the point".
static func read(city: CityWorld, collider: Object, _shape: int, point: Vector3) -> Dictionary:
	var out := {"material": -1, "wetness": 0.0, "frost": 0.0, "oil": 0.0, "burning": false, "charge": 0.0, "part": null, "temperature": 20.0}
	var part: RigidBody3D = collider as RigidBody3D
	out.part = part
	var f: VoxelFragment = city.bodies.fragment_of(part) if part else null
	if part is RubberBumperToy:
		out.material = Mat.RUBBER
		return out
	if part and not f:
		return out # anything else that is not voxels
	if f:
		out.material = f.get_material(point)
	else:
		for d in AXES:
			var hit := city.world.raycast(point + d * NEAR, -d, NEAR * 2.0)
			if not hit.is_empty():
				out.material = hit.material
				break
	var temp_delta := -1.0
	for d: Vector3 in [Vector3.ZERO] + AXES:
		var chem: Dictionary = f.get_chemistry(point + d * NEAR) if f else city.world.get_chemistry(point + d * NEAR)
		out.wetness = maxf(out.wetness, chem.get("wetness", 0.0))
		out.frost = maxf(out.frost, chem.get("frost", 0.0))
		out.oil = maxf(out.oil, chem.get("oil", 0.0))
		out.charge = maxf(out.charge, chem.get("charge", 0.0))
		out.burning = out.burning or chem.get("burning", false)
		var t := float(chem.get("temperature", 20.0))
		var dt := absf(t - 20.0)
		if dt > temp_delta:
			temp_delta = dt
			out.temperature = t
	return out


## The same as read(), cheaper, for a ray hit whose normal is known: one look into the surface instead of looking
## all round the point.
static func read_hit(city: CityWorld, hit: Dictionary, need_material := true) -> Dictionary:
	var out := {"material": -1, "wetness": 0.0, "frost": 0.0, "oil": 0.0, "burning": false, "charge": 0.0, "part": null, "temperature": 20.0}
	var inside: Vector3 = hit.position - hit.normal * NEAR
	var part: RigidBody3D = hit.collider as RigidBody3D
	out.part = part
	var f: VoxelFragment = city.bodies.fragment_of(part) if part else null
	if part is RubberBumperToy:
		out.material = Mat.RUBBER
		return out
	if part and not f:
		return out
	var chem: Dictionary
	if f:
		out.material = f.get_material(inside)
		chem = f.get_chemistry(inside)
	else:
		if need_material:
			var v := city.world.raycast(hit.position + hit.normal * NEAR, -hit.normal, NEAR * 2.0)
			out.material = v.get("material", -1)
		chem = city.world.get_chemistry(inside)
	out.wetness = chem.get("wetness", 0.0)
	out.frost = chem.get("frost", 0.0)
	out.oil = chem.get("oil", 0.0)
	out.charge = chem.get("charge", 0.0)
	out.burning = chem.get("burning", false)
	out.temperature = chem.get("temperature", 20.0)
	return out


## How slick a surface is, from 0.0 (dry) to 1.0 (glass or ice).
static func slip_factor(s: Dictionary) -> float:
	var mat := int(s.get("material", -1))
	if mat == Mat.GLASS or mat == Mat.ICE:
		return 1.0
	var out := 0.0
	var wet := float(s.get("wetness", 0.0))
	if wet > 0.25:
		out = maxf(out, lerpf(0.45, 0.70, clampf((wet - 0.25) / 0.75, 0.0, 1.0)))
	var frost := float(s.get("frost", 0.0))
	if frost > 0.35:
		out = maxf(out, lerpf(0.45, 0.70, clampf((frost - 0.35) / 0.65, 0.0, 1.0)))
	var oil := float(s.get("oil", 0.0))
	if oil > 0.25:
		out = maxf(out, lerpf(0.55, 0.75, clampf((oil - 0.25) / 0.75, 0.0, 1.0)))
	return out


## Too slick to climb without slipping: glass, ice, and anything wet, frosted or oiled.
static func is_slick(s: Dictionary) -> bool:
	return slip_factor(s) >= 0.35
