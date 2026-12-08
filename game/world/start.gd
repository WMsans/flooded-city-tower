class_name Start
## Where a run starts: open water off the place nearest the middle of the city, on a floating timber wreck.

const OFF := 120.0 ## metres out from the place's edge
const STEP := 10.0 ## metres nearer the middle, while that is not open water
const WRECK := Vector3(1.5, 0.25, 1.0) ## the wreck's half extents


## Open water OFF metres beyond the nearest place (floating islands and spires aside), toward the middle. y is 0.
static func find(g: CityTerrainGenerator) -> Vector3:
	var box := AABB()
	var near := INF
	for poi: Dictionary in g.get_pois():
		if poi.kind == &"floating_island" or poi.kind == &"spire":
			continue
		var c: Vector3 = (poi.aabb as AABB).get_center()
		if Vector2(c.x, c.z).length() < near:
			near = Vector2(c.x, c.z).length()
			box = poi.aabb
	var c := Vector2(box.get_center().x, box.get_center().z)
	var home := -c.normalized()
	var at := c + home * (absf(home.x) * box.size.x * 0.5 + absf(home.y) * box.size.z * 0.5 + OFF)
	for i in 100: # ponytail: a straight walk inward; a city with no open water on that line starts in a wall
		if not g.is_solid(Vector3(at.x, -0.5, at.y)) and not g.is_solid(Vector3(at.x, 0.5, at.y)):
			break
		at += home * STEP
	return Vector3(at.x, 0.0, at.y)


## A timber wreck floating at `at`.
static func wreck(city: CityWorld, at: Vector3) -> RigidBody3D:
	var xf := Transform3D(Basis(), at + Vector3(0, 0.4, 0))
	city.world.build_box(xf, WRECK, Mat.TIMBER, true)
	return city.bridge.tear_box(xf, WRECK, 5)
