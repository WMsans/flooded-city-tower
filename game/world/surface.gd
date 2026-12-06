class_name Surface
## What a body touches at a point: the material there and its state, from the part's own voxels or the terrain's.

const NEAR := 0.3 ## metres around the point that are looked at: the point itself is on the surface, between cells
const AXES: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]


## {material (-1 when unknown), wetness, frost, burning, charge, part (the part touched, or null)}. `collider` and
## `shape` as a collision reports them; null for terrain or for "whatever is at the point".
static func read(city: CityWorld, collider: Object, shape: int, point: Vector3) -> Dictionary:
	var out := {"material": -1, "wetness": 0.0, "frost": 0.0, "oil": 0.0, "burning": false, "charge": 0.0, "part": null}
	var part: RigidBody3D = null
	if collider is RigidBody3D:
		part = city.bonds.part_from_hit(collider, shape) if shape >= 0 else collider
	out.part = part
	var f: VoxelFragment = city.bridge.fragment_of(part) if part else null
	if part and not f:
		return out # a device, or anything else that is not voxels
	if f:
		out.material = f.get_material(point)
	else:
		for d in AXES:
			var hit := city.world.raycast(point + d * NEAR, -d, NEAR * 2.0)
			if not hit.is_empty():
				out.material = hit.material
				break
	for d: Vector3 in [Vector3.ZERO] + AXES:
		var chem: Dictionary = f.get_chemistry(point + d * NEAR) if f else city.world.get_chemistry(point + d * NEAR)
		out.wetness = maxf(out.wetness, chem.get("wetness", 0.0))
		out.frost = maxf(out.frost, chem.get("frost", 0.0))
		out.oil = maxf(out.oil, chem.get("oil", 0.0))
		out.charge = maxf(out.charge, chem.get("charge", 0.0))
		out.burning = out.burning or chem.get("burning", false)
	return out


## The same as read(), cheaper, for a ray hit whose normal is known: one look into the surface instead of looking
## all round the point. For things that touch many surfaces a second (climbers).
static func read_hit(city: CityWorld, hit: Dictionary, need_material := true) -> Dictionary:
	var out := {"material": -1, "wetness": 0.0, "frost": 0.0, "oil": 0.0, "burning": false, "charge": 0.0, "part": null, "temperature": 20.0}
	var inside: Vector3 = hit.position - hit.normal * NEAR
	var part: RigidBody3D = null
	if hit.collider is RigidBody3D:
		part = city.bonds.part_from_hit(hit.collider, hit.shape)
	out.part = part
	var f: VoxelFragment = city.bridge.fragment_of(part) if part else null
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


## Too slick to climb or to stand still on a slope: glass, ice, and anything wet, oiled, or frosted.
static func is_slick(s: Dictionary) -> bool:
	return s.material == Mat.GLASS or s.material == Mat.ICE or s.wetness > 0.3 or s.frost > 0.5 or s.get("oil", 0.0) > 0.3
