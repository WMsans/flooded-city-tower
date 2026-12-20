# tests/run.sh elements
# Elements x materials: one check for each cell of the spec's table that is not "nothing much", for fire, water,
# electricity and frost (wind is test_wind.gd; flesh is test_chem_body.gd). Each is set up side by side, measured
# against what the material does untouched.
extends TestLib

var world: VoxelWorld
var w: Dictionary
var slot := 0


## A block of `material`, 1.5 m a side, in its own place; its top's middle.
func block(material: int, half := Vector3(0.75, 0.75, 0.75)) -> Vector3:
	var at := Vector3(6 + (slot % 8) * 7, 4, 6 + (slot / 8) * 7)
	slot += 1
	world.build_box(Transform3D(Basis(), at), half, material, true)
	return at + Vector3(0, half.y - 0.25, 0)


func put(at: Vector3, values: Dictionary, life := 1.0, r := 1.0, rate := 8.0) -> void:
	world.add_element_sphere(at, r, values, life, rate)


func burning(at: Vector3) -> bool:
	return world.get_chemistry(at).burning


func material(at: Vector3) -> int:
	return world.raycast(at + Vector3(0, 3, 0), Vector3.DOWN, 4.0).get("material", -1)


func gone(at: Vector3) -> bool:
	return world.get_density(at) < 0.5


const FIRE := {"temperature": 600.0, "fire_strength": 1.0}
const WET := {"wetness": 1.0, "temperature": 20.0}
const STRIKE := {"charge": 1.0}
const COLD := {"temperature": -60.0}


func _run() -> void:
	w = await small_world()
	world = w.world
	# --- set everything up ---
	var timber_wet := block(Mat.TIMBER)
	var timber_dry := block(Mat.TIMBER)
	var timber_struck := block(Mat.TIMBER)
	var foam_fire := block(Mat.FOAM)
	var foam_struck := block(Mat.FOAM)
	var rubber_fire := block(Mat.RUBBER)
	var char_fire := block(Mat.CHAR)
	var char_wet := block(Mat.CHAR)
	var char_struck := block(Mat.CHAR)
	var char_dry_spark := block(Mat.CHAR)
	var steel_hot := block(Mat.STEEL)
	var glass_shock := block(Mat.GLASS)
	var glass_slow := block(Mat.GLASS)
	var ice_fire := block(Mat.ICE)
	var fuel_struck := block(Mat.FUEL, Vector3(0.5, 0.5, 0.5))
	var rubble_soak := block(Mat.RUBBLE)
	# rows of three blocks a charge must cross, 0.5 m apart from the strike
	var rows := {}
	for m in [Mat.STEEL, Mat.RUBBER, Mat.CONCRETE, -Mat.CONCRETE - 1]:
		var at := Vector3(6, 4, 30 + rows.size() * 4)
		world.build_box(Transform3D(Basis(), at + Vector3(3, 0, 0)), Vector3(3.5, 0.5, 0.5), absi(m) if m >= 0 else Mat.CONCRETE, true)
		rows[m] = at
	var water_at := Vector3(40, 4, 40)
	world.build_box(Transform3D(Basis(), water_at), Vector3(1.5, 0.5, 1.5), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), water_at + Vector3(0, 1, 0)), Vector3(1.0, 0.5, 1.0), Mat.WATER)
	await settle(world)

	# --- elements ---
	put(timber_wet, WET, 1.0)
	put(char_wet, WET, 1.0)
	put(char_dry_spark, {}, 0.1)
	put(rubble_soak, {"wetness": 1.0}, 3.0)
	for dx in [0.5, 3.0, 5.5]: # along the wet row only: water now seeps, and would run along the dry row from its edge
		put(rows[-Mat.CONCRETE - 1] + Vector3(dx, 0, 0), WET, 1.0, 1.4)
	await wait(1.2)
	for at in [foam_fire, rubber_fire, char_fire, steel_hot, glass_shock, glass_slow, ice_fire]:
		put(at, FIRE, 2.0)
	for at in [timber_wet, timber_dry, char_wet, char_dry_spark]: # a spark, not a blaze: a blaze dries what it burns
		put(at, {"temperature": 400.0, "fire_strength": 1.0}, 0.2, 0.6)
	put(water_at + Vector3(0, 1, 0), {"temperature": 400.0}, 4.0, 1.4)
	for at in [timber_struck, foam_struck, char_struck, fuel_struck]:
		put(at, STRIKE, 0.3)
	for m in rows:
		put(rows[m], STRIKE, 0.3, 0.6)
	var charge_end := {}
	for m in rows:
		charge_end[m] = 0.0
	var t_end := Time.get_ticks_msec() + 600
	while Time.get_ticks_msec() < t_end: # the most that reaches along each row: steel 5.5 m, wet concrete 1.5 m
		for m in rows:
			charge_end[m] = maxf(charge_end[m], world.get_chemistry(rows[m] + Vector3(5.5 if absi(m) == Mat.STEEL else 1.5, 0, 0)).charge)
		await physics_frame
	var foam_lit := burning(foam_fire)
	var foam_struck_lit := burning(foam_struck)
	await wait(1.6)

	# --- what happened ---
	print("timber")
	check(burning(timber_dry) and not burning(timber_wet), "a spark lights dry timber, not soaked (dry: %s, wet: %s)" % [burning(timber_dry), burning(timber_wet)])
	check(burning(timber_struck), "a strike lights dry timber")
	print("foam")
	check(not foam_lit, "foam does not ignite in fire")
	check(not foam_struck_lit and not burning(foam_struck), "foam does not ignite from a strike")
	print("rubber")
	check(burning(rubber_fire), "rubber catches")
	check(charge_end[Mat.RUBBER] < 0.05, "and carries no charge (%.2f)" % charge_end[Mat.RUBBER])
	print("char")
	check(world.get_chemistry(char_fire).temperature > 750.0, "char burns hotter than timber (%.0f)" % world.get_chemistry(char_fire).temperature)
	check(burning(char_dry_spark) and not burning(char_wet), "a spark relights char, not wet char")
	check(world.get_chemistry(char_struck).temperature > 30.0, "a charge heats char (%.0f)" % world.get_chemistry(char_struck).temperature)
	print("steel")
	check(charge_end[Mat.STEEL] > 0.2, "carries charge 5.5 m (%.2f)" % charge_end[Mat.STEEL])
	print("concrete")
	check(charge_end[Mat.CONCRETE] < 0.05 and charge_end[-Mat.CONCRETE - 1] > charge_end[Mat.CONCRETE],
		"1.5 m of it: dry it blocks charge, wet it carries some (%.2f, %.2f)" % [charge_end[Mat.CONCRETE], charge_end[-Mat.CONCRETE - 1]])
	print("fuel")
	check(gone(fuel_struck + Vector3(0, -0.25, 0)), "a strike sets fuel off")
	print("ice and water")
	check(gone(ice_fire + Vector3(0, -0.25, 0)) or inside_material(world, ice_fire + Vector3(0, -0.4, 0)) != Mat.ICE, "fire melts ice")
	check(not world.is_in_liquid(water_at + Vector3(0, 1, 0)), "heat boils water away")

	print("after the fire")
	var steel_t: float = world.get_chemistry(steel_hot).temperature
	await wait(6.0)
	check(world.get_chemistry(steel_hot).temperature > 150.0, "steel holds its heat (%.0f, then %.0f)" % [steel_t, world.get_chemistry(steel_hot).temperature])
	check(burning(rubber_fire), "rubber burns long")
	check(not gone(foam_fire) and inside_material(world, foam_fire + Vector3(0, -0.4, 0)) == Mat.FOAM, "foam survives fire unburnt")
	put(glass_shock, WET, 0.5, 1.0, 40.0)
	await wait(1.5)
	check(gone(glass_shock), "hot glass quenched cracks away")
	check(not gone(glass_slow), "hot glass left to cool does not")
	var soaked := inside_material(world, rubble_soak + Vector3(0, -0.4, 0))
	check(soaked == Mat.SLUDGE, "soaked rubble turns to sludge (%d)" % soaked)

	print("frozen")
	var brittle := {Mat.TIMBER: true, Mat.FOAM: true, Mat.RUBBER: true, Mat.CHAR: true, Mat.GLASS: true}
	var spots := {}
	for m in brittle:
		spots[m] = [block(m), block(m)]
		put(spots[m][0], COLD, 6.0, 1.2)
	await settle(world)
	await wait(5.0)
	for m in brittle:
		var d: VoxelMaterialDef = Mat.set_().materials[m]
		var blow := d.frozen_shatter_impulse * 1.1
		check(d.frozen_shatter_impulse > 0.0 and (d.shatter_impulse == 0.0 or blow < d.shatter_impulse), "%s: brittle when frozen (%.0f)" % [d.name, d.frozen_shatter_impulse])
		check(world.impact(spots[m][0] + Vector3(0, 0.2, 0), blow).changed and not world.impact(spots[m][1] + Vector3(0, 0.2, 0), blow).changed,
			"%s: frozen it breaks at a blow that leaves it whole warm" % d.name)

	print("floats and sinks")
	var c := await city()
	c.world.build_box(Transform3D(Basis(), Vector3(-4, 3, -4)), Vector3(1, 0.75, 1), Mat.FOAM, true)
	await settle(c.world)
	var foam: RigidBody3D = c.bodies.tear_box(Transform3D(Basis(), Vector3(-4, 3, -4)), Vector3(0.75, 0.5, 0.75), 250)
	foam.global_position = Vector3(16, 1, 0)
	await wait(2.0)
	check(foam.global_position.y > -0.5, "dry foam floats (%.1f)" % foam.global_position.y)
	c.world.add_element_sphere(foam.global_position, 1.5, {"wetness": 1.0}, 3.0, 8.0)
	await wait(4.0)
	check(foam.global_position.y > -0.5, "wet foam does not soak and stays afloat (%.1f)" % foam.global_position.y)

	print("steam geyser")
	var gpad := Vector3(28, 10, 0)
	c.world.build_box(Transform3D(Basis(), gpad), Vector3(8, 0.5, 4), Mat.CONCRETE, true)
	var gwall := Vector3(gpad.x - 2.0, gpad.y + 3.5, gpad.z)
	c.world.build_box(Transform3D(Basis(), gwall), Vector3(0.5, 3.0, 2.0), Mat.BRICK, true)
	await settle(c.world)
	var base := Vector3(gpad.x, gpad.y + 0.52, gpad.z)
	var p_base := player(c, base)
	var p_side := player(c, base + Vector3(4.0, 0.0, 0.0))
	var steam_bounces := [0]
	var hp_aloft := [p_base.health]
	var landed_back := [false]
	p_base.bounced.connect(func(src: StringName) -> void:
		if src == &"steam":
			steam_bounces[0] += 1)
	p_base.landed.connect(func(_m: int, _d: float, _b: bool) -> void:
		landed_back[0] = true)
	await until(1.0, func() -> bool: return p_base.is_on_floor() and p_side.is_on_floor())
	var y0 := p_base.global_position.y
	var side_y0 := p_side.global_position.y
	Geyser.erupt(c, base)
	var apex := y0
	var side_apex := side_y0
	for i in 160:
		await step(1)
		apex = maxf(apex, p_base.global_position.y)
		side_apex = maxf(side_apex, p_side.global_position.y)
		if not landed_back[0]:
			hp_aloft[0] = p_base.health
	var rise := apex - y0
	check(is_equal_approx(hp_aloft[0], Player.MAX_HEALTH), "geyser deals 0 damage (hp=%.1f)" % hp_aloft[0])
	check(rise >= 12.0 and rise <= 16.0, "geyser launches player 12..16 m (%.2f m)" % rise)
	check(p_base.chem.wet > 0.3, "geyser wets player (wet=%.2f)" % p_base.chem.wet)
	check(steam_bounces[0] == 1, "geyser emits bounced(&\"steam\") once (%d)" % steam_bounces[0])
	check(side_apex - side_y0 < 0.2, "player 4 m to the side is not lifted (%.2f m)" % (side_apex - side_y0))
	check(c.world.get_chemistry(gwall + Vector3(0.4, 0.0, 0.0)).wetness > 0.3, "wall in column gets wet")
	await until(3.0, func() -> bool: return c.get_children().filter(func(n: Node) -> bool: return n is Geyser).is_empty())
	check(c.get_children().filter(func(n: Node) -> bool: return n is Geyser).is_empty(), "geyser frees itself after LIFE")
	p_base.queue_free()
	p_side.queue_free()

	var cpad := Vector3(28, 10, -14)
	c.world.build_box(Transform3D(Basis(), cpad), Vector3(4, 0.5, 4), Mat.CONCRETE, true)
	var cwall := Vector3(cpad.x - 2.0, cpad.y + 3.5, cpad.z)
	c.world.build_box(Transform3D(Basis(), cwall), Vector3(0.5, 3.0, 2.0), Mat.BRICK, true)
	var fpad := Vector3(28, 10, 14)
	c.world.build_box(Transform3D(Basis(), fpad), Vector3(4, 0.5, 4), Mat.CONCRETE, true)
	await settle(c.world)

	var p_climb := player(c, Vector3(cpad.x - 0.6, cpad.y + 0.52, cpad.z))
	p_climb.rotation.y = PI * 0.5
	p_climb.intent = {"move": Vector2(0, -1)}
	check(await until(2.0, func() -> bool: return p_climb.state == Player.CLIMB and p_climb.global_position.y > cpad.y + 1.5),
		"climber latched onto dry brick wall")
	var climb_y0 := p_climb.global_position.y
	Geyser.erupt(c, Vector3(cpad.x - 1.0, cpad.y + 0.52, cpad.z))
	var climb_apex := climb_y0
	var stayed_unlatched := true
	for i in 80:
		await step(1)
		climb_apex = maxf(climb_apex, p_climb.global_position.y)
		if i >= 2 and p_climb.state == Player.CLIMB:
			stayed_unlatched = false
	check(stayed_unlatched and climb_apex - climb_y0 >= 12.0,
		"climber holding forward is released and launched by geyser (rise=%.2f m)" % (climb_apex - climb_y0))
	p_climb.queue_free()

	var p_fall := player(c, Vector3(fpad.x, fpad.y + 40.0, fpad.z))
	await until(2.0, func() -> bool: return p_fall.global_position.y < fpad.y + 10.0)
	var pre_peak := p_fall.peak_y
	Geyser.erupt(c, Vector3(fpad.x, fpad.y + 0.52, fpad.z))
	var caught := await until(0.5, func() -> bool: return p_fall.velocity.y > 0.0)
	check(caught and pre_peak >= fpad.y + 39.0 and p_fall.peak_y < fpad.y + 20.0,
		"falling WALK player caught by geyser resets peak_y (%.1f -> %.1f)" % [pre_peak, p_fall.peak_y])
	p_fall.queue_free()

	print("magnets")
	check(is_equal_approx(Magnet.REACH, 9.0) and is_equal_approx(Magnet.MOST, 40.0),
		"Magnet.REACH is 9.0 and MOST is 40.0 (%.1f, %.1f)" % [Magnet.REACH, Magnet.MOST])
	var mag_wall := Vector3(-18.0, 2.0, 0.0)
	c.world.build_box(Transform3D(Basis(), mag_wall), Vector3(2.0, 1.5, 0.5), Mat.STEEL, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-15.0, 1.5, 2.0)), Vector3(1.0, 0.5, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-18.0, 1.5, 6.0)), Vector3(1.0, 0.5, 1.0), Mat.CONCRETE, true)
	await settle(c.world)
	var p_mag := player(c, Vector3(-15.0, 2.1, 2.0))
	await until(1.0, func() -> bool: return p_mag.is_on_floor())

	var steel_raft := c.bodies.spawn(Vector3(-20.5, 0.3, -7.0), 1.4, Mat.FOAM)
	var foam_only_raft := c.bodies.spawn(Vector3(-15.5, 0.3, -7.0), 1.0, Mat.FOAM)
	var light_steel_raft := c.bodies.spawn(Vector3(-24.0, 0.3, -4.0), 2.0, Mat.TIMBER)
	check(steel_raft != null and foam_only_raft != null and light_steel_raft != null, "spawned test rafts for magnet")
	if steel_raft and foam_only_raft and light_steel_raft:
		var steel_raft_frag := c.bodies.fragment_of(steel_raft)
		steel_raft_frag.build_sphere(steel_raft.global_position + Vector3(0.0, 1.3, 0.0), 0.4, Mat.STEEL)
		var light_frag := c.bodies.fragment_of(light_steel_raft)
		light_frag.build_sphere(light_steel_raft.global_position + Vector3(0.0, 1.9, 0.0), 0.4, Mat.STEEL)
		await settle(c.world)
		await wait(1.0)
		var steel_mats := steel_raft_frag.get_materials()
		var light_mats := light_frag.get_materials()
		check(float(steel_mats.get(Mat.STEEL, 0.0)) > 0.0 and steel_raft.global_position.y > -0.5,
			"steel-ballasted raft holds steel and floats (steel=%.2f, y=%.2f)" % [float(steel_mats.get(Mat.STEEL, 0.0)), steel_raft.global_position.y])
		check(float(light_mats.get(Mat.STEEL, 0.0)) > 0.0,
			"light-steel timber raft holds < 15%% steel mass (steel=%.2f)" % float(light_mats.get(Mat.STEEL, 0.0)))
		var steel_z0 := steel_raft.global_position.z
		var foam_z0 := foam_only_raft.global_position.z
		var light_z0 := light_steel_raft.global_position.z
		c.world.build_box(Transform3D(Basis(), Vector3(-18.0, 3.5, 3.0)), Vector3(1.0, 0.5, 4.0), Mat.CONCRETE, true)
		await settle(c.world)
		c.pickups._spawn({"what": &"relic", "value": &"deep_tank", "at": Vector3(-18.0, 4.15, 6.0)})
		var relic_pickup := c.pickups.get_child(-1) as Pickup
		var pickup_z0 := relic_pickup.global_position.z
		c.world.add_element_sphere(mag_wall, 2.5, STRIKE, 4.0, 20.0)
		check(await until(3.0, func() -> bool: return steel_raft.global_position.z > steel_z0 + 1.0),
			"steel-ballasted raft 7 m from charged static steel wall moves toward it (%.2f -> %.2f)" % [steel_z0, steel_raft.global_position.z])
		check(absf(foam_only_raft.global_position.z - foam_z0) < 0.3,
			"plain foam raft 7 m from charged static steel wall does not move toward it (%.2f -> %.2f)" % [foam_z0, foam_only_raft.global_position.z])
		check(absf(light_steel_raft.global_position.z - light_z0) < 0.3,
			"raft under 15%% steel mass does not move toward charged static steel wall (%.2f -> %.2f)" % [light_z0, light_steel_raft.global_position.z])
		check(await until(3.0, func() -> bool: return relic_pickup.global_position.z < pickup_z0 - 1.0),
			"pickup 6 m from charged static steel wall moves toward it (%.2f -> %.2f)" % [pickup_z0, relic_pickup.global_position.z])
		check(await until(6.0, func() -> bool: return float(c.world.get_chemistry(mag_wall).get("charge", 0.0)) < Magnet.PULL),
			"charged static steel wall loses charge after strike")
		await wait(0.6)
		var pickup_settled := relic_pickup.global_position
		await wait(0.6)
		check(relic_pickup.global_position.distance_to(pickup_settled) < 0.05,
			"pickup stops moving after magnet charge drops (moved %.3f m)" % relic_pickup.global_position.distance_to(pickup_settled))
		relic_pickup.queue_free()

		c.pickups._spawn({"what": &"relic", "value": &"deep_tank", "at": Vector3(-18.0, 4.15, 6.0)})
		var floor_pickup := c.pickups.get_child(-1) as Pickup
		var floor_z0 := floor_pickup.global_position.z
		c.world.add_element_sphere(mag_wall, 2.5, STRIKE, 4.0, 20.0)
		check(await until(3.0, func() -> bool: return floor_pickup.global_position.z < floor_z0 - 2.0 and floor_pickup.global_position.y >= 4.0),
			"pickup resting on concrete floor slides horizontally toward lower charged steel wall (z: %.2f -> %.2f, y=%.2f)" % [floor_z0, floor_pickup.global_position.z, floor_pickup.global_position.y])
		floor_pickup.queue_free()

		steel_raft.queue_free()
		foam_only_raft.queue_free()
		light_steel_raft.queue_free()
	p_mag.queue_free()
