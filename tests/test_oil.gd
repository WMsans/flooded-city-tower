# tests/run.sh oil
# Oil chemistry in the game: fuel drum blast radius (no rim self-detonation), oil coat explosions, frost defusal,
# oiled surfaces/bodies, grip loss, and wind vapour flashback.
extends TestLib


func _run() -> void:
	var c := await city()
	var viewer := VoxelViewer.new()
	viewer.view_distance = 48.0
	viewer.chemistry_distance = 32.0
	viewer.position = Vector3(0, 12, 0)
	_root.add_child(viewer)
	await settle(c.world) # wait for chunks around y=10..20 to finish generating before building pads

	# Build a clean concrete platform above the foundation so tests don't collide with city geometry.
	var pad := Vector3(0, 10, 0)
	c.world.build_box(Transform3D(Basis(), pad), Vector3(12, 0.5, 6), Mat.CONCRETE, true)
	await settle(c.world)

	print("fuel drum blast keeps its own 5.5 m path without splattering explosive oil onto its rim")
	var drum_at := pad + Vector3(-8, 1.0, 0)
	var drum_booms: Array[Dictionary] = []
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		if at.distance_to(drum_at) < 12.0:
			drum_booms.append({"at": at, "radius": r}))
	c.world.build_cylinder(Transform3D(Basis(), drum_at), 0.45, 0.6, Mat.FUEL, true)
	await settle(c.world)
	c.world.add_element_sphere(drum_at, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	await wait(2.0)
	var drum_primary := drum_booms.filter(func(b: Dictionary) -> bool: return is_equal_approx(float(b.radius), 5.5))
	var drum_follow := drum_booms.filter(func(b: Dictionary) -> bool: return not is_equal_approx(float(b.radius), 5.5))
	check(drum_primary.size() == 1 and (drum_primary[0].at as Vector3).distance_to(drum_at) < 1.0
		and drum_follow.size() <= 1 and drum_follow.all(func(b: Dictionary) -> bool: return is_equal_approx(float(b.radius), 2.5)),
		"fuel drum fires one 5.5 m blast (only a thin support-oil follow-on allowed; booms=%s)" % str(drum_booms))
	var rim_after_drum := pad + Vector3(-1.5, 0.25, 0) # outside the 5.5 m blast hole, inside the 8.25 m fire rim
	var oil_near_drum: float = c.world.get_chemistry(rim_after_drum).get("oil", 0.0)
	check(c.world.get_density(rim_after_drum) > 0.5 and oil_near_drum < 0.05,
		"fuel drum blast leaves rim concrete intact with no unburnt oil splatter (oil=%.2f)" % oil_near_drum)

	print("non-fuel blast does not splatter oil")
	var bomb_pad := pad + Vector3(8, 0.25, 0)
	c.world.explode(bomb_pad + Vector3(0, 0.7, 0), 2.5, 250)
	await wait(1.0)
	var oil_near_bomb: float = c.world.get_chemistry(bomb_pad + Vector3(1.5, 0.0, 0)).get("oil", 0.0)
	check(oil_near_bomb < 0.05, "non-fuel explosion does not splatter oil (%.2f)" % oil_near_bomb)

	print("large oiled body detonates once even when its transitions exceed one apply batch")
	var big_at := Vector3(14, 12, 24)
	c.world.build_sphere(big_at, 1.9, Mat.CONCRETE)
	await settle(c.world)
	var big_booms: Array[Dictionary] = []
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		if at.distance_to(big_at) < 8.0:
			big_booms.append({"at": at, "radius": r}))
	c.world.add_element_sphere(big_at, 2.5, {"oil": 1.0}, 0.8, 20.0)
	await wait(1.0)
	c.world.add_element_sphere(big_at, 2.5, {"temperature": 700.0, "fire_strength": 1.0}, 0.6, 20.0)
	await wait(1.5)
	check(big_booms.size() == 1 and is_equal_approx(big_booms[0].radius, 4.0),
		"large oiled body explodes once with radius 4.0 (count=%d, booms=%s)" % [big_booms.size(), str(big_booms)])

	print("oiled concrete wall explodes when lit by burning timber shot")
	var oil_wall := Vector3(20, 12, 16) # isolated from drum_at, within 32 m chemistry zone
	var frost_wall := Vector3(-20, 12, 16)
	c.world.build_box(Transform3D(Basis(), oil_wall), Vector3(2.5, 2.5, 0.5), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), frost_wall), Vector3(2.5, 2.5, 0.5), Mat.CONCRETE, true)
	await settle(c.world)
	var wall_booms: Array[Dictionary] = []
	var frost_booms: Array[Vector3] = []
	var water_booms: Array[Vector3] = []
	var water_pool := Vector3(0, 20, 20) + Vector3(-4, 1.0, 0)
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		if at.distance_to(oil_wall) < 6.0:
			wall_booms.append({"at": at, "radius": r})
		if at.distance_to(frost_wall) < 6.0:
			frost_booms.append(at)
		if at.distance_to(water_pool) < 6.0:
			water_booms.append(at))
	c.world.add_element_sphere(oil_wall + Vector3(0, 0, -0.25), 1.4, {"oil": 1.0}, 0.6, 20.0)
	await wait(0.7)
	var coated_oil: float = c.world.get_chemistry(oil_wall + Vector3(0, 0, -0.25)).get("oil", 0.0)
	check(coated_oil > 0.3, "oil coats concrete wall (%.2f)" % coated_oil)
	var p_shot := player(c, oil_wall + Vector3(0, -1.5, -2.8))
	p_shot.active = false
	await step(2)
	p_shot.look_at_point(oil_wall)
	await step(2)
	stock(p_shot, Mat.TIMBER, 10, {"temperature": 700.0, "fire_strength": 1.0})
	check(p_shot.sprayer.spray_once(), "fired burning timber shot at oiled concrete wall")
	await wait(2.0)
	p_shot.queue_free()
	check(wall_booms.size() == 1 and wall_booms[0].radius >= 2.5 and wall_booms[0].radius <= 4.0,
		"oiled concrete wall explodes once with radius 2.5..4.0 (count=%d, radii=%s)" % [wall_booms.size(), str(wall_booms)])
	check(c.world.get_density(oil_wall) < 0.5, "oiled concrete wall has a hole after blast")

	print("frosted oil coat does not explode when lit")
	c.world.add_element_sphere(frost_wall + Vector3(0, 0, -0.25), 1.2, {"frost": 1.0, "temperature": -40.0}, 6.0, 10.0)
	await until(4.0, func() -> bool: return c.world.get_chemistry(frost_wall + Vector3(0, 0, -0.25)).get("frost", 0.0) > 0.5)
	c.world.add_element_sphere(frost_wall + Vector3(0, 0, -0.25), 1.0, {"oil": 1.0}, 0.6, 20.0)
	await wait(0.7)
	c.world.add_element_sphere(frost_wall + Vector3(0, 0, -0.25), 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 0.6, 10.0)
	await wait(3.0)
	check(frost_booms.is_empty(), "frosted oil coat produces no explosion in 3 s (got %d)" % frost_booms.size())

	print("oiled surface and body")
	check(Surface.is_slick({"material": Mat.CONCRETE, "wetness": 0.0, "frost": 0.0, "oil": 0.5}), "oiled surface is slick")
	var p := player(c, pad + Vector3(0, 0.55, -3))
	p.active = false
	await step(2)
	p.chem.wet = 1.0
	p.chem.add(&"oiled", 1.0)
	check(p.chem.oiled > 0.8, "player becomes oiled (%.2f)" % p.chem.oiled)
	p.chem.add(&"burning", 0.6)
	check(p.chem.burning > 0.3, "oiled wet player catches fire despite being wet (%.2f)" % p.chem.burning)
	p.chem.add(&"frozen", 0.7)
	check(p.chem.burning < 0.05, "frost still puts out oiled fire (%.2f)" % p.chem.burning)
	p.queue_free()

	print("oiled player grip loss and smear")
	var wall_at := pad + Vector3(0, 3.0, -5.0)
	c.world.build_box(Transform3D(Basis(), wall_at), Vector3(3.0, 2.5, 0.5), Mat.BRICK, true)
	await settle(c.world)
	var p2 := player(c, pad + Vector3(0, 0.55, -3.8))
	p2.active = false
	p2.rotation.y = 0.0
	await step(2)
	check(p2._try_climb(), "unoiled player grips dry brick wall")
	p2.state = Player.WALK
	p2.chem.add(&"oiled", 1.0)
	check(not p2._try_climb(), "oiled player loses grip on dry brick wall")
	await wait(1.0)
	var smeared: float = c.world.get_chemistry(pad + Vector3(0, 0.25, -3.8)).get("oil", 0.0)
	check(smeared >= 0.3, "oiled player smears slick oil onto touched concrete (%.2f)" % smeared)
	var oiled_before: float = p2.chem.oiled
	await wait(1.5)
	check(p2.chem.oiled < oiled_before - 0.002, "stationary oiled player decays instead of locking at 1.0 (%.4f -> %.4f)" % [oiled_before, p2.chem.oiled])
	p2.queue_free()

	print("fuel fragment blast keeps its own 5.5 m path")
	var fpad := pad + Vector3(0, 0, -14)
	var fpad_booms: Array[Dictionary] = []
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		if at.distance_to(fpad) < 10.0:
			fpad_booms.append({"at": at, "radius": r}))
	c.world.build_box(Transform3D(Basis(), fpad), Vector3(8, 0.5, 5), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(0.75, 0.75, 0.75), Mat.FUEL, true)
	await settle(c.world)
	var fuel_frag := c.bodies.tear_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(0.45, 0.45, 0.45), 250)
	c.world.dig_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(1.0, 1.0, 1.0), 250, true)
	await settle(c.world)
	if fuel_frag:
		fuel_frag.global_position = fpad + Vector3(0, 1.0, 0)
		fuel_frag.freeze = true
		c.world.add_element_sphere(fuel_frag.global_position, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	await wait(2.0)
	check(fpad_booms.size() == 1 and is_equal_approx(fpad_booms[0].radius, 5.5),
		"exploding fuel fragment fires once with radius 5.5 (count=%d, booms=%s)" % [fpad_booms.size(), str(fpad_booms)])
	var frag_rim_oil: float = c.world.get_chemistry(fpad + Vector3(6.5, 0.25, 0)).get("oil", 0.0)
	check(frag_rim_oil < 0.05, "exploding fuel fragment leaves no explosive oil splatter on rim (%.2f)" % frag_rim_oil)

	print("wind vapour flashback")
	# 1) Unfrozen fuel upwind + flame downwind -> vapour flashes back and ignites/blasts fuel.
	# Separate pads 10 m apart in Z so fuel_up's 5.5 m blast (8.25 m heat rim) cannot reach the control lanes.
	var vpad := Vector3(0, 20, 0)
	for z_off in [0.0, 10.0, -10.0, 20.0]:
		c.world.build_box(Transform3D(Basis(), vpad + Vector3(0, 0, z_off)), Vector3(8, 0.5, 1.5), Mat.CONCRETE, true)
	var fuel_up := vpad + Vector3(-4, 1.0, 0)
	var timber_down := vpad + Vector3(0, 1.0, 0)
	c.world.build_box(Transform3D(Basis(), fuel_up), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	c.world.build_box(Transform3D(Basis(), timber_down), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	# 2) Unfrozen fuel with NO downwind flame -> must NOT ignite.
	var fuel_alone := vpad + Vector3(-4, 1.0, 10.0)
	c.world.build_box(Transform3D(Basis(), fuel_alone), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	# 3) Frozen fuel upwind + flame downwind -> must NOT ignite.
	var fuel_frozen := vpad + Vector3(-4, 1.0, -10.0)
	var timber_down2 := vpad + Vector3(0, 1.0, -10.0)
	c.world.build_box(Transform3D(Basis(), fuel_frozen), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	c.world.build_box(Transform3D(Basis(), timber_down2), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	# 4) Oiled voxel water pool upwind + 400 C spark downwind (no burning timber) -> flashes back and ignites oiled water.
	var water_lane := vpad + Vector3(0, 0, 20.0)
	c.world.build_box(Transform3D(Basis(), water_lane + Vector3(-4, 1.0, 0)), Vector3(1.0, 0.5, 1.0), Mat.WATER)
	await settle(c.world)
	c.world.add_element_sphere(water_lane + Vector3(-4, 1.0, 0), 1.0, {"oil": 1.0}, 0.6, 20.0)
	c.world.add_element_sphere(fuel_frozen, 1.0, {"frost": 1.0, "temperature": -40.0}, 4.0, 8.0)
	c.world.add_element_sphere(timber_down, 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	c.world.add_element_sphere(timber_down2, 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	c.world.add_element_sphere(water_lane + Vector3(0, 0.25, 0), 0.7, {"temperature": 450.0}, 2.0, 20.0) # hot spark on concrete, not burning
	await wait(1.0)
	var winds: Array[WindCone] = []
	for z_off in [0.0, 10.0, -10.0, 20.0]:
		var w := WindCone.new()
		_root.add_child(w)
		w.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), vpad + Vector3(-6.0, 1.4, z_off))
		w.length = 8.0
		w.angle = 12.0
		w.blowing = true
		winds.append(w)
	await wait(2.5)
	for w in winds:
		w.queue_free()
	check(c.world.get_density(fuel_up) < 0.5, "wind vapour flashes back from downwind flame to ignite fuel")
	check(c.world.get_density(fuel_alone) > 0.5, "wind over fuel with no downwind flame does not ignite")
	check(c.world.get_density(fuel_frozen) > 0.5, "wind over frozen fuel with downwind flame does not ignite")
	check(not water_booms.is_empty(), "wind vapour flashes back from downwind spark to detonate oiled water")

	print("blasts launch players and lit sea oil slicks explode")
	check(c.blast is Blast, "city exposes Blast at city.blast")
	var thin_speed := sqrt(2.0 * 24.0 * 10.0)
	check(is_equal_approx(Blast.launch_speed(1.0), thin_speed)
		and is_equal_approx(Blast.launch_speed(2.5), thin_speed)
		and is_equal_approx(Blast.launch_speed(3.25), lerpf(thin_speed, 30.5, 0.5))
		and is_equal_approx(Blast.launch_speed(4.0), 30.5)
		and is_equal_approx(Blast.launch_speed(5.5), 34.6)
		and is_equal_approx(Blast.launch_speed(8.0), 34.6),
		"Blast.launch_speed piecewise-linear curve matches spec (thin=%.2f, mid=%.2f)" % [thin_speed, lerpf(thin_speed, 30.5, 0.5)])
	var bpad := Vector3(28, 10, -24)
	c.world.build_box(Transform3D(Basis(), bpad), Vector3(12, 0.5, 4), Mat.CONCRETE, true)
	await settle(c.world)
	var near_hit: Dictionary = c.world.raycast(bpad + Vector3(1.0, 3.0, 0.0), Vector3.DOWN, 4.0)
	var far_hit: Dictionary = c.world.raycast(bpad + Vector3(8.0, 3.0, 0.0), Vector3.DOWN, 4.0)
	var near_y: float = near_hit.position.y if not near_hit.is_empty() else bpad.y + 0.5
	var far_y: float = far_hit.position.y if not far_hit.is_empty() else bpad.y + 0.5
	var p_near := player(c, Vector3(bpad.x + 1.0, near_y + 0.02, bpad.z))
	var p_far := player(c, Vector3(bpad.x + 8.0, far_y + 0.02, bpad.z))
	var near_bounces := [0]
	var far_bounces := [0]
	p_near.bounced.connect(func(src: StringName) -> void:
		if src == &"blast":
			near_bounces[0] += 1)
	p_far.bounced.connect(func(src: StringName) -> void:
		if src == &"blast":
			far_bounces[0] += 1)
	await until(1.0, func() -> bool: return p_near.is_on_floor() and p_far.is_on_floor())
	var start_y := p_near.global_position.y
	var blast_at := Vector3(p_near.global_position.x - 1.0, start_y, p_near.global_position.z)
	c.world.explode(blast_at, 4.0, 4, 800.0)
	var peak := start_y
	for i in 120:
		await step(1)
		peak = maxf(peak, p_near.global_position.y)
	check(is_equal_approx(p_near.health, 95.0), "player 1 m from 4.0 blast loses 5 HP (%.1f)" % p_near.health)
	check(peak - start_y >= 16.0, "player 1 m from 4.0 blast rises >= 16 m (%.2f m)" % [peak - start_y])
	check(near_bounces[0] == 1, "player 1 m from 4.0 blast emits bounced(&\"blast\") once (%d)" % near_bounces[0])
	check(is_equal_approx(p_far.health, 100.0) and p_far.velocity == Vector3.ZERO and far_bounces[0] == 0,
		"player 8 m away is untouched (hp=%.1f, vel=%s, bounces=%d)" % [p_far.health, str(p_far.velocity), far_bounces[0]])
	p_near.queue_free()
	p_far.queue_free()

	var cpad := Vector3(28, 10, -36)
	c.world.build_box(Transform3D(Basis(), cpad), Vector3(4, 0.5, 4), Mat.CONCRETE, true)
	await settle(c.world)
	var p_chest := player(c, Vector3(cpad.x + 1.0, cpad.y + 0.52, cpad.z))
	await until(1.0, func() -> bool: return p_chest.is_on_floor())
	c.world.explode(Vector3(p_chest.global_position.x - 1.0, p_chest.global_position.y + 1.4, p_chest.global_position.z), 4.0, 4, 800.0)
	check(p_chest.velocity.y > 0.0, "chest-height blast (feet.y + 1.4) 1 m away launches player upward (vy=%.2f)" % p_chest.velocity.y)
	p_chest.queue_free()

	c.flood.level = 8.0
	var slick_at := Vector3(-36.0, 8.0, 0.0)
	var slick_booms: Array[Dictionary] = []
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		if Vector2(at.x - slick_at.x, at.z - slick_at.z).length() < 8.0:
			slick_booms.append({"at": at, "radius": r}))
	c.hazards.add(slick_at, Mat.FUEL, {})
	await step(2)
	c.hazards.ignite(slick_at)
	await step(4)
	check(slick_booms.size() == 1 and is_equal_approx(slick_booms[0].radius, 4.0) and c.hazards.zones.is_empty(),
		"lit oil slick zone produces one 4.0 m explosion and clears (count=%d, booms=%s)" % [slick_booms.size(), str(slick_booms)])

	var wpad := Vector3(-36, 9, 20)
	c.world.build_box(Transform3D(Basis(), wpad), Vector3(1.0, 0.5, 1.0), Mat.CONCRETE, true)
	await settle(c.world)
	var p_dive := player(c, Vector3(wpad.x + 1.0, wpad.y + 0.55, wpad.z))
	await until(1.0, func() -> bool: return p_dive.is_on_floor())
	c.world.explode(Vector3(wpad.x, wpad.y + 0.55, wpad.z), 4.0, 4, 800.0)
	await until(4.0, func() -> bool: return p_dive.state == Player.SWIM)
	check(p_dive.state == Player.SWIM and is_equal_approx(p_dive.health, 95.0),
		"blast-launched player landing in deep water takes 0 fall damage (state=%d, hp=%.1f)" % [p_dive.state, p_dive.health])
	p_dive.queue_free()
