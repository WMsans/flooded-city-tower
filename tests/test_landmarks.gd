# tests/run.sh landmarks
# Live elemental landmarks: where a seed puts them, how they keep the voxels round them live, that what the siphon takes
# there carries the state (there is no infusing), and the flood drowning one.
extends TestLib

var c: CityWorld


## Puts `p` on the foundation at 3 m from `at`, looking at it, with an empty tank.
func _aim(p: Player, at: Vector3) -> void:
	p.global_position = Vector3(at.x, 2.1, at.z + 3.0)
	p.velocity = Vector3.ZERO
	await step(3)
	p.look_at_point(at)
	await step(2)
	empty_tank(p)


func _run() -> void:
	print("placement")
	var box := func(x: float) -> AABB: return AABB(Vector3(x, 0, 0), Vector3.ONE)
	var lacking := Landmarks.pick([{"kind": &"ruin_cluster", "aabb": box.call(90.0)}, {"kind": &"island", "aabb": box.call(50.0)},
		{"kind": &"ship", "aabb": box.call(70.0)}, {"kind": &"floating_island", "aabb": box.call(120.0)}])
	var kinds := lacking.map(func(e: Dictionary) -> StringName: return e.kind)
	check(kinds.has(&"boiler") and kinds.has(&"cryo") and kinds.has(&"mast"),
		"a city short of a kind of place still gets all three (%s)" % [kinds])
	var g := CityTerrainGenerator.new()
	var short: Array[int] = []
	var floating: Array[String] = []
	for s in range(1, 21):
		g.seed = s
		var plan := Landmarks.deal(g)
		var have := plan.map(func(e: Dictionary) -> StringName: return e.kind)
		if not (have.has(&"boiler") and have.has(&"cryo") and have.has(&"mast")):
			short.append(s)
		for e in plan:
			var at: Vector3 = e.at
			if at.y < 1.0 or not g.is_solid(at + Vector3.DOWN * Landmark.CORE):
				floating.append("seed %d %s %s" % [s, e.kind, at])
	check(short.is_empty(), "seeds 1..20 all have a boiler, a cryo and a mast (%s short)" % [short])
	check(floating.is_empty(), "every landmark stands on something above the water (%s)" % [floating])

	c = await city()
	check(c.landmarks.plan == Landmarks.deal(c.generator) and c.landmarks.pending() == c.landmarks.plan.size(),
		"the city lays out its seed's landmarks")

	print("freighter boiler smoke plumes")
	var boilers: Array[Dictionary] = c.landmarks.plan.filter(func(e: Dictionary) -> bool: return e.kind == &"boiler")
	var other_kinds := c.landmarks.plan.filter(func(e: Dictionary) -> bool: return e.kind == &"cryo" or e.kind == &"mast" or e.kind == &"embers")
	var plumes := _plume_nodes(c.landmarks)
	var matched := 0
	for e in boilers:
		if _plume_at(c.landmarks, (e.at as Vector3) + Vector3.UP * 1.5) != null:
			matched += 1
	check(boilers.size() > 0 and plumes.size() == boilers.size() and matched == boilers.size(),
		"one smoke plume per boiler on lay(), none for cryo/mast/embers (%d plumes, %d boilers, %d other)"
		% [plumes.size(), boilers.size(), other_kinds.size()])

	var surfaces := 0
	var non_emissive := true
	var dark := true
	var ranged := true
	for plume in plumes:
		for n in plume.find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			ranged = ranged and gi.visibility_range_end >= 500.0
			var mat: Material = null
			if gi is MeshInstance3D:
				var mi := gi as MeshInstance3D
				mat = mi.material_override
				if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
					mat = mi.mesh.surface_get_material(0)
			elif gi is CPUParticles3D:
				var ps := gi as CPUParticles3D
				if ps.mesh != null and ps.mesh.get_surface_count() > 0:
					mat = ps.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				surfaces += 1
				var sm := mat as StandardMaterial3D
				non_emissive = non_emissive and not sm.emission_enabled
				var col := sm.albedo_color
				dark = dark and col.r <= 0.25 and col.g <= 0.25 and col.b <= 0.3
	check(surfaces > 0 and non_emissive and dark and ranged,
		"smoke uses non-emissive dark charcoal with 550 m visibility range (%d surfaces)" % surfaces)

	var before := plumes.size()
	c.landmarks.lay()
	var relaid := _plume_nodes(c.landmarks)
	check(before == boilers.size() and relaid.size() == boilers.size(),
		"calling lay() again replaces plumes cleanly without doubling (%d -> %d for %d boilers)"
		% [before, relaid.size(), boilers.size()])

	var flooded_at: Vector3 = boilers[0].at
	var target := _plume_at(c.landmarks, flooded_at + Vector3.UP * 1.5)
	check(target != null, "the boiler at %s has a smoke plume" % flooded_at)
	var flooded := false
	if target != null:
		c.flood.level = flooded_at.y + Landmark.CORE + 0.1
		var deadline := Time.get_ticks_msec() + 1000
		while Time.get_ticks_msec() < deadline and is_instance_valid(target):
			await physics_frame
		flooded = not is_instance_valid(target)
	check(flooded, "raising the flood above a boiler extinguishes its plume within 1.0 s")
	c.flood.level = 0.0
	await wait(0.8)
	var remaining := _plume_nodes(c.landmarks)
	check(_plume_at(c.landmarks, flooded_at + Vector3.UP * 1.5) == null,
		"the drowned boiler's plume stays gone once the water is lowered (%d remain)" % remaining.size())

	c.world.build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)
	await settle(c.world)

	print("a ship boiler lays a fuel drum and an unlit oil pool beside it")
	var ship: Dictionary = c.generator.get_pois().filter(func(p: Dictionary) -> bool: return p.kind == &"ship")[0]
	var ship_at: Vector3 = Landmarks._stand(c.generator, ship.aabb)
	var drum_at := Landmark.fuel_spot(c.generator, ship_at, 0.0)
	var pool_at := Landmark.fuel_spot(c.generator, ship_at, -PI * 0.5)
	check(drum_at.is_finite() and pool_at.is_finite(), "a real ship deck has clear fuel spots beside its boiler")
	var fuel_viewer := VoxelViewer.new()
	fuel_viewer.view_distance = 48.0
	fuel_viewer.chemistry_distance = 32.0
	fuel_viewer.position = ship_at + Vector3.UP * 2.0
	_root.add_child(fuel_viewer)
	await until(60.0, func() -> bool:
		return c.world.is_area_ready(AABB(ship_at - Vector3(8, 8, 8), Vector3(16, 16, 16)), true))
	c.landmarks._spawn({"kind": &"boiler", "at": ship_at})
	await settle(c.world)
	await wait(0.8)
	var drum_hit := c.world.raycast(drum_at + Vector3(0, 2.0, 0), Vector3.DOWN, 2.5)
	check(not drum_hit.is_empty() and int(drum_hit.material) == Mat.FUEL,
		"ship boiler lays a Mat.FUEL drum beside it (%s)" % str(drum_hit.get("material", -1)))
	var oil_chem: Dictionary = c.world.get_chemistry(pool_at + Vector3(0, 0.4, 0))
	check(float(oil_chem.get("oil", 0.0)) > 0.3, "the pool cell carries oil (%.2f)" % float(oil_chem.get("oil", 0.0)))
	check(not bool(oil_chem.get("burning", true)), "the oil cell is not burning")
	var ship_boiler := c.landmarks.source_at(ship_at, 0.1)
	if ship_boiler:
		ship_boiler.queue_free()
	fuel_viewer.queue_free()

	print("what the siphon takes there carries the state")
	var boiler_at := Vector3(-6.0, 2.0 + Landmark.CORE, -4.0)
	var cryo_at := Vector3(0.0, 2.0 + Landmark.CORE, -4.0)
	var mast_at := Vector3(6.0, 2.0 + Landmark.CORE, -4.0)
	for e: Dictionary in [{"kind": &"boiler", "at": boiler_at}, {"kind": &"cryo", "at": cryo_at}, {"kind": &"mast", "at": mast_at}]:
		c.landmarks._spawn(e)
	await settle(c.world)
	var boiler := c.landmarks.source_at(boiler_at, 0.1)
	check(boiler != null and boiler.kind == &"boiler" and boiler.alive, "source_at finds the boiler")
	check(c.landmarks.source_at(boiler_at + Vector3.UP * 3.0, 2.0) == null, "and nothing beyond reach")
	var p := player(c, Vector3(0, 2.1, 2))
	p.sprayer.relics.add(&"intake")
	p.sprayer.relics.add(&"intake")
	await wait(1.5)
	check(float(c.world.get_chemistry(boiler_at).temperature) > 600.0, "the boiler keeps its own voxels hot (%.0f C)"
		% float(c.world.get_chemistry(boiler_at).temperature))
	for row: Array in [[boiler_at, &"temperature", 400.0], [cryo_at, &"frost", 0.3], [mast_at, &"charge", 0.3]]:
		var heap := (row[0] as Vector3) + Vector3(0, 1.2, 0)
		c.world.build_box(Transform3D(Basis(), heap), Vector3(0.5, 0.5, 0.5), Mat.SAND, true)
		await settle(c.world)
		await wait(1.2)
		await _aim(p, heap)
		var took := p.sprayer.siphon_once() + p.sprayer.siphon_once()
		var m := p.sprayer.tank.dominant()
		check(took > 0 and float(p.sprayer.tank.state_of(m).get(row[1], 0.0)) > row[2],
			"material siphoned beside the %s carries its %s (%s)" % [row[1], row[1], p.sprayer.tank.state_of(m).get(row[1], 0.0)])

	await _aim(p, cryo_at)
	check(p.sprayer.siphon_once() == 0 and p.sprayer.tank.empty(), "a landmark's core is not carved, and nothing is taken")
	var core_before := c.world.get_density(cryo_at)
	check(core_before > 0.5, "the core is built")
	var dug: Dictionary = c.world.dig_sphere(cryo_at, 1.0, 5)
	check(c.world.get_density(cryo_at) == core_before, "the core cannot be dug at hardness 5 (the sand heap beside it can: %s)" % dug.changed)

	print("a surface too hard to carve gives nothing")
	var slab_at := Vector3(1.5, 2.6, 1.5)
	c.world.build_box(Transform3D(Basis(), slab_at), Vector3(0.8, 0.6, 0.8), Mat.STEEL, true)
	await settle(c.world)
	c.world.add_element_sphere(slab_at, 1.5, {"charge": 1.0}, 5.0, 20.0)
	await wait(0.5)
	await _aim(p, slab_at)
	stock(p, Mat.TIMBER, 10)
	check(p.sprayer.siphon_once() == 0 and p.sprayer.tank.amount_of(Mat.TIMBER) == 10 and float(p.sprayer.tank.state_of(Mat.TIMBER).charge) == 0.0,
		"live charged steel is not carved at hardness 3, and charges nothing")

	print("the flood takes a landmark")
	var top := boiler_at.y + Landmark.CORE
	c.flood.rise_to(top + 0.1, 0.1)
	check(await until(2.0, func() -> bool: return c.flood.level > top), "the flood covers it")
	check(not boiler.alive and c.landmarks.source_at(boiler_at, 1.0) == null, "the boiler is dead")
	await step(2)
	check(not boiler.is_physics_processing(), "and stops stamping heat")
	c.flood.level = 0.0
	await wait(1.2)
	check(not boiler.alive and c.landmarks.source_at(boiler_at, 1.0) == null, "and stays dead once the water is gone")

	# any flame on a char island crawls through the whole of it (the stone in it relays the heat), so a source
	# that sits on one must not light it
	print("embers on a char island set nothing alight")
	c.world.build_box(Transform3D(Basis(), Vector3(0, 12, 0)), Vector3(8, 2, 4), Mat.CHAR, true)
	for i in range(-7, 8):
		for k in range(-3, 4):
			for y in [11.0, 12.0, 13.0, 14.0]:
				var lump := Vector3(i + 0.5 * (k % 2), y, k)
				c.world.dig_sphere(lump, 0.5, 250)
				c.world.build_sphere(lump, 0.5, Mat.WEATHERED_STONE)
	await settle(c.world)
	var embers_at := Vector3(-6.0, 14.0 + Landmark.CORE, 0.0)
	c.landmarks._spawn({"kind": &"embers", "at": embers_at})
	var most := 0
	for i in 24:
		await wait(0.25)
		most = maxi(most, c.world.get_burning_points(AABB(Vector3(-10, 9, -6), Vector3(20, 8, 12)), 20000).size())
	var heat := float(c.world.get_chemistry(embers_at + Vector3.DOWN * 0.9).temperature)
	check(most == 0 and heat > 350.0, "hot enough for char (%.0f C) but nothing burns (%d cells)" % [heat, most])

	print("landmarks appear as their ground loads")
	var plan := c.landmarks.plan
	var at: Vector3 = plan[0].at
	for e in plan:
		if (e.at as Vector3).length() < at.length():
			at = e.at
	var waiting := c.landmarks.pending()
	var viewer := VoxelViewer.new()
	viewer.view_distance = 64.0
	viewer.position = at
	_root.add_child(viewer)
	p.active = false
	p.set_physics_process(false)
	p.global_position = at + Vector3.UP * 2.0
	check(await until(120.0, func() -> bool: return c.landmarks.source_at(at, 1.0) != null), "one appears at %s" % [at])
	check(c.landmarks.pending() < waiting and c.world.get_density(at) > 0.5, "with its core, off the waiting list")

	print("a pedestal drops its relic when undermined")
	var g7 := CityTerrainGenerator.new()
	g7.seed = 7
	var spot := Vector3.INF
	for tier: StringName in [&"crate_low", &"crate_mid"]:
		for pt: Vector3 in g7.get_spawn_points(tier):
			if _on_pedestal(g7, pt):
				spot = pt
				break
		if spot.is_finite():
			break
	check(spot.is_finite(), "seed 7 has a relic pedestal")
	if spot.is_finite():
		var ped_viewer := VoxelViewer.new()
		ped_viewer.view_distance = 48.0
		ped_viewer.chemistry_distance = 32.0
		ped_viewer.position = spot
		_root.add_child(ped_viewer)
		check(await until(60.0, func() -> bool: return c.world.is_area_ready(
			AABB(spot - Vector3(5, 5, 5), Vector3(10, 10, 10)), true)), "the pedestal's ground is loaded")
		c.pickups._spawn({"what": &"relic", "value": &"intake", "at": spot})
		var pickup := c.pickups.get_child(-1) as Pickup
		check(await until(2.0, func() -> bool: return pickup.global_position.y < spot.y - 0.4),
			"its relic settles onto the pedestal top (%.2f -> %.2f)" % [spot.y, pickup.global_position.y])
		var y0 := pickup.global_position.y
		await settle(c.world)
		c.world.dig_box(Transform3D(Basis(), Vector3(spot.x, spot.y - 1.6, spot.z)), Vector3(0.85, 1.7, 0.85), 250, true)
		check(await until(3.0, func() -> bool: return pickup.global_position.y < y0 - 0.5),
			"digging out the support drops the relic within 3 s (%.2f -> %.2f)" % [y0, pickup.global_position.y])
		pickup.queue_free()
		ped_viewer.queue_free()


## Smoke plume nodes owned under Landmarks' plume root.
static func _plume_nodes(l: Landmarks) -> Array[Node]:
	var root: Variant = l.get("_plume_root")
	if root is Node3D and is_instance_valid(root):
		return (root as Node3D).get_children()
	return []


## The smoke plume node at `pos`, or null.
static func _plume_at(l: Landmarks, pos: Vector3) -> Node3D:
	for n in _plume_nodes(l):
		if n is Node3D and (n as Node3D).position.distance_to(pos) < 0.01:
			return n as Node3D
	return null


## Whether `pt` stands on a thin 1 m Timber or Rubble support column.
static func _on_pedestal(g: CityTerrainGenerator, pt: Vector3) -> bool:
	var under := pt - Vector3(0, 1.2, 0)
	var mat := g.get_material(under)
	if mat != Mat.TIMBER and mat != Mat.RUBBLE:
		return false
	var probe := pt - Vector3(0, 1.4, 0)
	if not g.is_solid(probe):
		return false
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if g.is_solid(probe + d * 0.85):
			return false
	return true
