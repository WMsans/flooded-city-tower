class_name Start
## Where a run starts: open water off the place nearest the middle of the city, on a floating timber wreck.

const PIER_BACK_DIST := 24.0 ## metres behind the Starter Pier's rear edge: ~20 m of open water
const STEP := 2.0 ## metres further out while that is not open water
const WRECK := Vector3(1.5, 0.25, 1.0) ## the wreck's half extents
const SHARDS := 6 ## buoyant shards spawned around the starting wreck
const SHARD_MIN_R := 2.8 ## clear of the wreck's half extents
const SHARD_MAX_R := 5.2 ## within 6 m of the wreck


## Open water ~20 m behind the Starter Pier opposite its relic. y is 0.
static func find(g: CityTerrainGenerator) -> Vector3:
	var p := _relic(g)
	var dir := Vector2(p.x, p.z).normalized()
	var at := -dir * PIER_BACK_DIST
	for i in 100: # ponytail: a straight walk outward; a city with no open water on that line starts in a wall
		if not g.is_solid(Vector3(at.x, -0.5, at.y)) and not g.is_solid(Vector3(at.x, 0.5, at.y)):
			break
		at -= dir * STEP
	return Vector3(at.x, 0.0, at.y)


## The Dawn 1 camera focus: across the Starter Pier and Bloody Burn toward the anchor island.
static func aim_target(g: CityTerrainGenerator) -> Vector3:
	return _relic(g) + Vector3.UP * 1.0


static func _relic(g: CityTerrainGenerator) -> Vector3:
	var pts := g.get_spawn_points(&"starter_relic")
	if pts.size() > 0:
		return pts[0]
	return Vector3(cos(g.get_starter_pier_yaw()), 0.0, sin(g.get_starter_pier_yaw())) * 10.5


## A timber wreck floating at `at`, with 6 large floating buoyant chunks within 6 m.
static func wreck(city: CityWorld, at: Vector3) -> RigidBody3D:
	var xf := Transform3D(Basis(), at + Vector3(0, 0.4, 0))
	city.world.build_box(xf, WRECK, Mat.TIMBER, true)
	var body := city.bodies.tear_box(xf, WRECK, 5)
	if city.debris != null:
		var water_y := city.flood.level if city.flood != null else at.y
		for i in SHARDS:
			var angle := TAU * float(i) / float(SHARDS) + 0.35
			var dist := lerpf(SHARD_MIN_R, SHARD_MAX_R, float(i % 2))
			var shard_at := Vector3(at.x + cos(angle) * dist, water_y + 0.25, at.z + sin(angle) * dist)
			var mat := Mat.FOAM if i % 2 == 0 else Mat.TIMBER
			city.debris.spawn_floating(shard_at, mat)
	return body
