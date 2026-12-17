# tests/run.sh landmarks
# Live elemental landmarks: where a seed puts them, the infusion rule, infusing at them and at live hard surfaces,
# and Review Focus 5 (the flood drowns one while a player infuses at it).
extends TestLib

var c: CityWorld


## Puts `p` on the foundation at 3 m from `at`, looking at it, and empties its chamber into `mat` (-1: leaves it empty).
func _aim(p: Player, at: Vector3, mat: int) -> Chamber:
	p.global_position = Vector3(at.x, 2.1, at.z + 3.0)
	p.velocity = Vector3.ZERO
	await step(3)
	p.look_at_point(at)
	await step(2)
	var ch := p.sprayer.active_chamber()
	ch.take(ch.amount)
	ch.fill(mat, {"temperature": 20.0}, 10)
	return ch


func _run() -> void:
	print("infusion rule")
	var cold := {"frost": 1.0, "temperature": -40.0}
	var hot := {"temperature": 900.0, "fire_strength": 1.0}
	var warm := {"temperature": 700.0}
	var out := Chamber.infuse(Mat.WATER, {"temperature": 20.0}, cold)
	check(out[0] == Mat.ICE and float(out[1].frost) > 0.5 and float(out[1].temperature) == -40.0, "water at frost becomes ice")
	out = Chamber.infuse(Mat.WATER, {"temperature": 20.0}, hot)
	check(out[0] == Mat.WATER and float(out[1].temperature) == 900.0 and float(out[1].fire_strength) == 0.0,
		"water at heat is hot water, never burning")
	check(Chamber.infuse(Mat.SAND, {}, hot)[0] == Mat.GLASS, "sand at refining heat becomes glass")
	check(Chamber.infuse(Mat.RUSTED_STEEL, {}, hot)[0] == Mat.STEEL, "rusted steel at refining heat becomes steel")
	check(Chamber.infuse(Mat.SAND, {}, warm)[0] == Mat.SAND, "700 C does not refine")
	Landmarks.heat_active = true
	check(Landmarks.refine_heat() == Mat.REFINE_HEAT - 200.0 and Chamber.infuse(Mat.SAND, {}, warm)[0] == Mat.GLASS,
		"a Heat front lowers the refining heat by 200")
	Landmarks.heat_active = false
	out = Chamber.infuse(Mat.TIMBER, {"temperature": 600.0, "fire_strength": 0.2}, {"temperature": 500.0, "fire_strength": 0.6})
	check(out[0] == Mat.TIMBER and float(out[1].fire_strength) == 0.6 and float(out[1].temperature) == 600.0,
		"the source's fields are taken only where stronger")
	out = Chamber.infuse(Mat.ICE, {"temperature": -40.0, "frost": 1.0}, {"charge": 1.0})
	check(out[0] == Mat.ICE and float(out[1].charge) == 1.0 and float(out[1].temperature) == -40.0,
		"charge charges and leaves the rest alone")
	check(Chamber.infuse(-1, {}, hot) == [-1, {}], "nothing in, nothing out")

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

	print("infusing at landmarks")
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
	await wait(1.5)
	check(float(c.world.get_chemistry(boiler_at).temperature) > 600.0, "the boiler keeps its own voxels hot (%.0f C)"
		% float(c.world.get_chemistry(boiler_at).temperature))

	var ch := await _aim(p, cryo_at, Mat.WATER)
	var got := p.sprayer.siphon_once()
	check(got > 0 and ch.material == Mat.ICE and float(ch.state.frost) > 0.5 and ch.amount == 10,
		"water at the cryo-vault freezes, no units added (got %d, mat %d, amount %d)" % [got, ch.material, ch.amount])
	ch = await _aim(p, boiler_at, Mat.TIMBER)
	p.sprayer.siphon_once()
	check(ch.material == Mat.TIMBER and float(ch.state.fire_strength) > 0.5 and ch.amount == 10, "timber at the boiler burns")
	ch = await _aim(p, mast_at, Mat.STEEL)
	p.sprayer.siphon_once()
	check(ch.material == Mat.STEEL and float(ch.state.charge) > 0.5, "steel at the mast is charged")
	ch = await _aim(p, boiler_at, -1)
	check(p.sprayer.siphon_once() == 0 and ch.empty(), "an empty chamber at the boiler stays empty")

	var core_before := c.world.get_density(cryo_at)
	check(core_before > 0.5, "the core is built")
	var dug: Dictionary = c.world.dig_sphere(cryo_at, 1.0, 5)
	check(not dug.changed and c.world.get_density(cryo_at) == core_before, "the core cannot be dug at pressure 5")

	print("live surfaces too hard to carve")
	var slab_at := Vector3(3.0, 2.6, 4.0)
	c.world.build_box(Transform3D(Basis(), slab_at), Vector3(0.8, 0.6, 0.8), Mat.STEEL, true)
	await settle(c.world)
	ch = await _aim(p, slab_at, Mat.TIMBER)
	check(p.sprayer.siphon_once() == 0 and float(ch.state.charge) == 0.0, "dead steel gives nothing")
	c.world.add_element_sphere(slab_at, 1.5, {"charge": 1.0}, 5.0, 20.0)
	await wait(0.5)
	check(p.sprayer.siphon_once() > 0 and float(ch.state.charge) > 0.3, "charged steel charges the carrier")

	print("Review Focus 5: the flood takes a landmark mid-infusion")
	ch = await _aim(p, boiler_at, Mat.TIMBER)
	check(p.sprayer.siphon_once() > 0, "infusing at the boiler")
	var top := boiler_at.y + Landmark.CORE
	c.flood.rise_to(top + 0.1, 0.1)
	check(await until(2.0, func() -> bool: return c.flood.level > top), "the flood covers it")
	check(not boiler.alive and c.landmarks.source_at(boiler_at, 1.0) == null, "the boiler is dead")
	c.flood.rise_to(4.5, 0.0) # over the player's head: the ray meets the core before any water
	await step(2)
	ch.take(ch.amount)
	ch.fill(Mat.WATER, {"temperature": 20.0}, 10)
	p.look_at_point(boiler_at)
	check(p.sprayer.siphon_once() == 0 and ch.material == Mat.WATER, "nor under water")
	c.flood.level = 0.0
	await wait(1.2)
	check(not boiler.alive and c.landmarks.source_at(boiler_at, 1.0) == null, "and stays dead once the water is gone")
	ch = await _aim(p, boiler_at, Mat.TIMBER) # dry again, so the ray meets the core and only the landmark's death stops it
	check(p.sprayer.siphon_once() == 0 and float(ch.state.get(&"fire_strength", 0.0)) == 0.0, "and infuses nothing")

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
