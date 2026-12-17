# tests/run.sh siphon_spray
# Chambers and Siphon-Sprayer: decay, pressure tiers, debris/fragment/terrain/flood siphoning,
# state-carrying spray, combat damage/chem, self-guard, vent, climbing routing, and Review Focus 1 & 4.
extends TestLib

var c: CityWorld


func _climber_at(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = at
	return k


func _run() -> void:
	print("chamber unit")
	var ch := Chamber.new()
	check(ch.empty() and ch.material == -1 and ch.amount == 0, "new chamber starts empty")
	check(ch.accepts(Mat.FOAM), "empty chamber accepts foam")
	var added := ch.fill(Mat.FOAM, {"temperature": 100.0, "fire_strength": 0.8}, 10)
	check(added == 10 and ch.amount == 10 and ch.material == Mat.FOAM, "fill stores material and amount")
	check(ch.accepts(Mat.FOAM) and not ch.accepts(Mat.TIMBER), "non-full chamber accepts same material only")
	added = ch.fill(Mat.FOAM, {"temperature": 20.0, "fire_strength": 0.0}, 10)
	check(added == 10 and ch.amount == 20 and is_equal_approx(float(ch.state.temperature), 60.0), "fill blends state weighted by amounts")
	check(ch.fill(Mat.FOAM, {}, Chamber.CAPACITY) == Chamber.CAPACITY - 20 and ch.amount == Chamber.CAPACITY, "fill caps at CAPACITY")
	check(not ch.accepts(Mat.FOAM), "full chamber rejects same material")
	check(ch.take(25) == 25 and ch.amount == Chamber.CAPACITY - 25, "take decrements amount")
	check(ch.take(Chamber.CAPACITY) == Chamber.CAPACITY - 25 and ch.empty() and ch.material == -1, "taking all empties chamber")

	var decay_ch := Chamber.new()
	decay_ch.fill(Mat.TIMBER, {"temperature": 100.0, "fire_strength": 0.8}, 5)
	decay_ch.decay(Chamber.DECAY_HALF_LIFE, {"temperature": 20.0})
	check(is_equal_approx(float(decay_ch.state.temperature), 60.0), "Chamber.decay halves temperature - ambient in 90 s (%.2f)" % float(decay_ch.state.temperature))
	check(is_equal_approx(float(decay_ch.state.fire_strength), 0.4), "Chamber.decay halves fire_strength toward 0 in 90 s (%.2f)" % float(decay_ch.state.fire_strength))

	check(SiphonSprayer.damage(0) == 0.0 and SiphonSprayer.damage(1) == 0.0 and SiphonSprayer.damage(2) == 5.0
		and SiphonSprayer.damage(3) == 15.0 and SiphonSprayer.damage(4) == 30.0 and SiphonSprayer.damage(5) == 60.0,
		"SiphonSprayer.damage matches hardness table")

	c = await city()

	print("siphon foam, concrete, pressure")
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.FOAM, true)
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(5.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 3.0, 4.0)), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(5.0, 3.5, 4.0)), Vector3(1.0, 1.5, 1.5), Mat.ROCK, true)
	await settle(c.world)

	var p := player(c, Vector3(-5.0, 2.1, -1.5))
	await step(4)
	check(p.sprayer != null and p.sprayer is SiphonSprayer, "player has $Sprayer of SiphonSprayer")
	check(p.sprayer.chambers.size() == 1 and p.sprayer.active == 0 and p.sprayer.pressure == 1
		and p.sprayer.nozzles == [&"stream"] and p.sprayer.nozzle == &"stream", "sprayer initial state")

	p.look_at_point(Vector3(-5.0, 3.2, -4.0))
	await step(2)
	var foam_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, SiphonSprayer.REACH[0])
	check(not foam_hit.is_empty(), "foam wall is within pressure 1 reach")
	var foam_dens_before: float = c.world.get_density(foam_hit.position)
	var gained := p.sprayer.siphon_once() + p.sprayer.siphon_once() # a dig is less than a unit: two make one
	check(gained > 0 and p.sprayer.chambers[0].material == Mat.FOAM and p.sprayer.chambers[0].amount > 0,
		"siphoning foam fills chamber 0 (gained=%d, amt=%d)" % [gained, p.sprayer.chambers[0].amount])
	check(c.world.get_density(foam_hit.position) < foam_dens_before, "foam density at hit drops")

	p.sprayer.vent()
	await step(2)
	check(p.sprayer.chambers[0].empty(), "vent clears chamber")

	p.global_position = Vector3(0.0, 2.1, -1.5)
	await step(2)
	p.look_at_point(Vector3(0.0, 3.2, -4.0))
	await step(2)
	var conc_dens_before: float = c.world.get_density(Vector3(0.0, 3.2, -4.0))
	check(p.sprayer.siphon_once() == 0 and p.sprayer.chambers[0].empty(), "siphoning concrete at pressure 1 takes nothing")
	check(is_equal_approx(c.world.get_density(Vector3(0.0, 3.2, -4.0)), conc_dens_before), "concrete density unchanged at pressure 1")
	p.sprayer.raise_pressure(3)
	check(p.sprayer.pressure == 3, "raise_pressure(3) sets pressure to 3")
	p.sprayer.raise_pressure(2)
	check(p.sprayer.pressure == 3, "raise_pressure(2) does not lower pressure")
	check(p.sprayer.siphon_once() + p.sprayer.siphon_once() + p.sprayer.siphon_once() > 0 and p.sprayer.chambers[0].material in [Mat.CONCRETE, Mat.BROKEN_CONCRETE],
		"at pressure 3 siphons concrete (or, once into it, the broken concrete inside)")
	p.sprayer.vent()
	await step(2)

	print("Review Focus 4: full / mismatched single chamber refuses without digging")
	var p_one := player(c, Vector3(5.0, 2.1, -1.5))
	p_one.sprayer.raise_pressure(2)
	await step(2)
	p_one.look_at_point(Vector3(5.0, 3.2, -4.0))
	await step(2)
	var timber_dens: float = c.world.get_density(Vector3(5.0, 3.2, -4.0))
	p_one.sprayer.chambers[0].fill(Mat.FOAM, {}, 10)
	check(p_one.sprayer.siphon_once() == 0 and p_one.sprayer.chambers[0].material == Mat.FOAM and p_one.sprayer.chambers[0].amount == 10,
		"non-full foam chamber refuses timber")
	check(is_equal_approx(c.world.get_density(Vector3(5.0, 3.2, -4.0)), timber_dens), "timber density unchanged with non-full foam chamber")
	p_one.sprayer.chambers[0].fill(Mat.FOAM, {}, Chamber.CAPACITY)
	check(p_one.sprayer.siphon_once() == 0 and p_one.sprayer.chambers[0].amount == Chamber.CAPACITY,
		"full foam chamber refuses timber")
	check(is_equal_approx(c.world.get_density(Vector3(5.0, 3.2, -4.0)), timber_dens), "timber density unchanged with full foam chamber")
	p_one.queue_free()

	print("burning timber siphon -> spray onto rock wall")
	var burn_at := Vector3(-4.2, 3.2, 4.0)
	c.world.add_element_sphere(Vector3(-5.0, 3.2, 4.0), 1.8, {"temperature": 600.0, "fire_strength": 1.0}, 3.0, 10.0)
	check(await until(4.0, func() -> bool: return c.world.get_chemistry(burn_at).get("burning", false)), "timber wall ignited")
	p.global_position = Vector3(-1.5, 2.1, 4.0)
	await step(2)
	p.look_at_point(burn_at)
	await step(2)
	for spot: Vector3 in [burn_at, burn_at + Vector3(0, 0.6, 0.6)]: # a dig is under a unit: two holes' worth
		p.look_at_point(spot)
		await step(2)
		for i in 4:
			p.sprayer.step(0.3, true, false)
	check(p.sprayer.chambers[0].amount >= 3 and p.sprayer.chambers[0].material == Mat.TIMBER, "siphoned burning timber (%d)" % p.sprayer.chambers[0].amount)
	check(float(p.sprayer.chambers[0].state.get(&"fire_strength", 0.0)) > 0.3,
		"burning timber carries fire_strength > 0.3 (%.2f)" % float(p.sprayer.chambers[0].state.get(&"fire_strength", 0.0)))

	p.global_position = Vector3(1.5, 2.1, 4.0)
	await step(2)
	p.look_at_point(Vector3(4.0, 3.5, 3.5))
	await step(2)
	var rock_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 6.0)
	check(p.sprayer.spray_once(), "sprayed burning timber shot")
	for _i in 2:
		await wait(0.15)
		p.sprayer.spray_once()
	await wait(0.5)
	await settle(c.world)
	var built_at: Vector3 = rock_hit.position + rock_hit.normal * 0.25
	check(await until(1.5, func() -> bool: return float(c.world.get_chemistry(built_at).get("fire_strength", 0.0)) > 0.0),
		"sprayed burning timber carries fire_strength > 0 onto rock wall (%.2f)" % float(c.world.get_chemistry(built_at).get("fire_strength", 0.0)))
	var built_ray: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 6.0)
	var built_mat := inside_material(c.world, rock_hit.position + rock_hit.normal * 0.45)
	check(int(built_ray.get("material", -1)) == Mat.TIMBER and built_mat == Mat.TIMBER,
		"sprayed shot built Mat.TIMBER onto rock wall (ray=%s, inside=%d)" % [built_ray.get("material", -1), built_mat])

	print("flood siphon and water spray")
	p.sprayer.vent()
	await step(2)
	c.flood.level = 1.0
	p.global_position = Vector3(7.5, 2.1, 0.0)
	await step(2)
	p.look_at_point(Vector3(9.0, 1.0, 0.0))
	await step(2)
	check(p.sprayer.siphon_once() > 0 and p.sprayer.chambers[0].material == Mat.WATER, "siphoning flood fills Mat.WATER")
	p.sprayer.step(0.5, true, false)
	check(p.sprayer.chambers[0].amount >= 2, "holding siphon continues filling flood water")
	c.flood.level = 0.0

	p.global_position = Vector3(1.5, 2.1, 5.0)
	await step(2)
	p.look_at_point(Vector3(4.0, 3.5, 5.0))
	await step(2)
	var wet_wall_dens: float = c.world.get_density(Vector3(4.0, 3.5, 5.0))
	check(p.sprayer.spray_once(), "sprayed water at rock wall")
	await wait(0.4)
	await settle(c.world)
	check(is_equal_approx(c.world.get_density(Vector3(4.0, 3.5, 5.0)), wet_wall_dens), "water builds nothing (density unchanged)")
	check(await until(1.5, func() -> bool: return float(c.world.get_chemistry(Vector3(4.25, 3.5, 5.0)).get("wetness", 0.0)) > 0.3),
		"water wets rock wall (wetness=%.2f)" % float(c.world.get_chemistry(Vector3(4.25, 3.5, 5.0)).get("wetness", 0.0)))

	print("climber combat and chem transfer")
	var gunner := player(c, Vector3(-2.5, 2.1, 6.2))
	gunner.active = false
	c.world.build_box(Transform3D(Basis(), Vector3(4.5, 3.0, 6.2)), Vector3(0.4, 1.5, 1.5), Mat.CONCRETE, true)
	await settle(c.world)
	var k := _climber_at(Vector3(1.5, 2.7, 6.2))
	await wait(0.8)
	gunner.sprayer.chambers[0].fill(Mat.FOAM, {"oil": 1.0}, 1)
	gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
	await step(2)
	check(gunner.sprayer.spray_once(), "foam shot away")
	var fastest := [0.0]
	await until(0.5, func() -> bool:
		fastest[0] = maxf(fastest[0], Vector2(k.linear_velocity.x, k.linear_velocity.z).length())
		return false)
	check(is_equal_approx(k.health, Climber.HEALTH) and fastest[0] > 2.0,
		"foam shot moves climber without hurting (hp=%.0f, spd=%.1f)" % [k.health, fastest[0]])
	check(k.chem.oiled > 0.3, "foam shot transfers carried oil state to Climber ChemBody (%.2f)" % k.chem.oiled)
	await wait(0.6)
	gunner.sprayer.chambers[0].fill(Mat.STEEL, {}, 1)
	gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
	await step(2)
	check(gunner.sprayer.spray_once(), "steel shot away")
	check(await until(1.0, func() -> bool: return k.mode == Climber.DEAD), "steel shot deals damage(5)=60 and kills climber")
	gunner.queue_free()

	print("a shot does not fill the screen")
	p.sprayer.vent()
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 1)
	p.look_at_point(p.camera.global_position + Vector3(0, 10, 20))
	await step(2)
	check(p.sprayer.spray_once(), "a shot into the sky")
	var shot: MeshInstance3D = p.sprayer._projectiles[-1].node
	check(shot.scale.x < 0.1, "small while it is at the eye (%.2f)" % shot.scale.x)
	await wait(0.4)
	check(is_equal_approx(shot.scale.x, 1.0), "and its own size once away (%.2f)" % shot.scale.x)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 1)
	p.look_at_point(p.camera.global_position + Vector3(0, 20, 1))
	await step(2)
	check(p.sprayer.spray_once(), "a shot straight up")
	shot = p.sprayer._projectiles[-1].node
	var top := [0.0, 1.0] # how high, and its size there
	await until(2.2, func() -> bool:
		if is_instance_valid(shot) and shot.global_position.y >= top[0]:
			top[0] = shot.global_position.y
			top[1] = shot.scale.x
		return false)
	check(top[0] > p.camera.global_position.y + 15.0 and is_equal_approx(top[1], 1.0),
		"its own size at the top of its arc too (%.2f, %.0f m up)" % [top[1], top[0] - p.camera.global_position.y])

	print("self-guard")
	p.sprayer.vent()
	await step(2)
	p.global_position = Vector3(0.0, 2.1, 1.0)
	await step(2)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 5)
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	p.sprayer.spray_once()
	await wait(0.3)
	check(p.sprayer.chambers[0].amount == 5, "self-guard refunds shot at feet (%d == 5)" % p.sprayer.chambers[0].amount)

	print("debris siphon and vent cap")
	var shard := c.debris.spawn_piece(Vector3(-2.0, 2.5, 2.0), Mat.STEEL)
	await step(4)
	p.sprayer.vent()
	await step(2)
	p.global_position = Vector3(-2.0, 2.1, 0.0)
	await step(2)
	p.look_at_point(shard.global_position)
	await step(2)
	check(p.sprayer.siphon_once() == 1 and p.sprayer.chambers[0].material == Mat.STEEL, "siphoning TerrainDebris shard takes 1 unit")
	await step(2)
	check(not is_instance_valid(shard), "siphoned shard is freed")

	p.sprayer.vent()
	await step(2)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 20)
	var before_vent := c.debris.piece_count()
	p.sprayer.vent()
	await step(2)
	var spawned_vent := c.debris.piece_count() - before_vent
	check(p.sprayer.chambers[0].empty() and spawned_vent > 0 and spawned_vent <= 8,
		"vent empties chamber and spawns <= 8 shards (%d)" % spawned_vent)

	print("Review Focus 1: fragment freed mid-hold")
	c.world.build_box(Transform3D(Basis(), Vector3(2.0, 8.0, 2.0)), Vector3(0.6, 0.6, 0.6), Mat.FOAM, true)
	c.world.build_box(Transform3D(Basis(), Vector3(2.0, 8.0, 4.0)), Vector3(0.6, 0.6, 0.6), Mat.FOAM, true)
	await settle(c.world)
	var frag_a: RigidBody3D = c.bodies.tear_box(Transform3D(Basis(), Vector3(2.0, 8.0, 2.0)), Vector3(0.6, 0.6, 0.6), 250)
	var frag_b: RigidBody3D = c.bodies.tear_box(Transform3D(Basis(), Vector3(2.0, 8.0, 4.0)), Vector3(0.6, 0.6, 0.6), 250)
	c.world.dig_box(Transform3D(Basis(), Vector3(2.0, 8.0, 2.0)), Vector3(0.8, 0.8, 0.8), 250, true)
	c.world.dig_box(Transform3D(Basis(), Vector3(2.0, 8.0, 4.0)), Vector3(0.8, 0.8, 0.8), 250, true)
	await settle(c.world)
	if frag_a and frag_b:
		frag_a.freeze = true
		frag_b.freeze = true
		frag_a.global_position = Vector3(2.0, 3.6, 1.5)
		frag_b.global_position = Vector3(2.0, 3.6, 3.0)
	p.global_position = Vector3(2.0, 2.1, -0.5)
	await step(2)
	p.look_at_point(Vector3(2.0, 3.6, 1.5))
	await step(2)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 1)
	var drawn := func() -> float: return p.sprayer.chambers[0].amount + p.sprayer.chambers[0].part # a dig is under a unit
	p.sprayer.step(0.0, true, false)
	var amt_after_a: float = drawn.call()
	check(amt_after_a > 1.0 and p.sprayer.chambers[0].material == Mat.FOAM, "first step siphoned frag_a (%.2f)" % amt_after_a)
	if is_instance_valid(frag_a):
		frag_a.queue_free()
	p.sprayer.step(0.25, true, false)
	check(drawn.call() > amt_after_a,
		"second step after queue_free keeps working on frag_b (%.2f -> %.2f)" % [amt_after_a, drawn.call()])
	if is_instance_valid(frag_b):
		frag_b.queue_free()

	print("siphon and spray while climbing")
	p.sprayer.vent()
	await step(2)
	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 6.0, -7.0)), Vector3(2.5, 4.0, 0.5), Mat.FOAM, true)
	await settle(c.world)
	p.global_position = Vector3(-3.0, 2.1, -5.0)
	p.look_at_point(Vector3(-3.0, 3.5, -6.5))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(2.0, func() -> bool: return p.state == Player.CLIMB), "player latched onto foam wall")
	await wait(0.3)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	p.look_at_point(p.global_position + Vector3(1.5, 2.5, -1.5))
	await step(2)
	p.intent = {"move": Vector2.ZERO, "jump": false, "siphon": true, "spray": false}
	await wait(0.25)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	check(p.state == Player.CLIMB and p.sprayer.chambers[0].amount > 0 and p.sprayer.chambers[0].material == Mat.FOAM,
		"siphoning while CLIMB works (amt=%d)" % p.sprayer.chambers[0].amount)

	var spray_target := Vector3(-4.8, p.global_position.y + 1.65, -6.5)
	p.look_at_point(spray_target)
	await step(2)
	var climb_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 8.0)
	var amt_before_climb_spray := p.sprayer.chambers[0].amount
	p.intent = {"move": Vector2.ZERO, "jump": false, "siphon": false, "spray": true}
	await step(2)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(0.5)
	await settle(c.world)
	check(p.state == Player.CLIMB and p.sprayer.chambers[0].amount < amt_before_climb_spray,
		"spraying while CLIMB spends chamber (%d -> %d)" % [amt_before_climb_spray, p.sprayer.chambers[0].amount])
	if not climb_hit.is_empty():
		var build_spot: Vector3 = climb_hit.position + climb_hit.normal * 0.25
		check(c.world.get_density(build_spot) > 0.5, "spraying while CLIMB builds onto wall (dens=%.2f)" % c.world.get_density(build_spot))

	print("chambers, nozzles, input actions, fragment spray, player hit")
	p.sprayer.vent()
	await step(2)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, 5)
	check(p.sprayer.add_chamber() and p.sprayer.add_chamber() and not p.sprayer.add_chamber(), "add_chamber caps at 3")
	p.sprayer.select(0)
	p.global_position = Vector3(5.0, 2.1, -1.5)
	await step(2)
	p.look_at_point(Vector3(5.0, 3.2, -4.0))
	await step(2)
	check(p.sprayer.siphon_once() + p.sprayer.siphon_once() > 0 and p.sprayer.chambers[1].material == Mat.TIMBER and p.sprayer.chambers[0].material == Mat.FOAM,
		"siphoning different material targets first empty chamber when active cannot accept")
	p.sprayer.select(2)
	check(p.sprayer.active == 2, "select(2) sets active chamber")
	p.sprayer.add_nozzle(&"wide_coat")
	p.sprayer.cycle_nozzle()
	check(p.sprayer.nozzle == &"wide_coat", "cycle_nozzle advances through unlocked nozzles")
	p.sprayer.cycle_nozzle()
	check(p.sprayer.nozzle == &"stream", "cycle_nozzle wraps back to stream")

	for act: StringName in [&"siphon", &"spray", &"chamber_1", &"chamber_2", &"chamber_3",
			&"chamber_next", &"chamber_prev", &"nozzle_cycle", &"vent", &"interact"]:
		check(InputMap.has_action(act), "InputMap has %s" % act)
	for old_act: StringName in [&"primary", &"secondary", &"scroll_up", &"scroll_down"]:
		check(not InputMap.has_action(old_act), "InputMap removed %s" % old_act)

	# Spray onto a fragment body -> fragment grows and takes carried state.
	var raft_body: RigidBody3D = c.bodies.spawn(Vector3(-1.0, 6.0, 0.0), 0.7, Mat.FOAM)
	check(raft_body != null, "spawned fragment body for spray test")
	if raft_body:
		raft_body.freeze = true
		raft_body.global_position = Vector3(-1.0, 3.5, 0.0)
		var raft_frag: VoxelFragment = c.bodies.fragment_of(raft_body)
		var vol0 := raft_frag.get_volume()
		p.global_position = Vector3(-1.0, 2.1, -2.5)
		await step(2)
		p.look_at_point(raft_body.global_position)
		await step(2)
		p.sprayer.chambers[2].fill(Mat.TIMBER, {"oil": 1.0}, 2)
		check(p.sprayer.spray_once(), "sprayed onto fragment body")
		await wait(0.4)
		await settle(c.world)
		check(raft_frag.get_volume() > vol0, "spraying fragment body grew volume (%.2f -> %.2f)" % [vol0, raft_frag.get_volume()])
		var max_oil := 0.0
		for dx in [-0.25, 0.25]:
			for dy in [-0.25, 0.25]:
				for dz in [-0.75, -1.1]:
					var pt := raft_body.global_position + Vector3(dx, dy, dz)
					max_oil = maxf(max_oil, float(raft_frag.get_chemistry(pt).get("oil", 0.0)))
		check(max_oil > 0.3, "spraying fragment body stamped oil state (%.2f)" % max_oil)
		raft_body.queue_free()

	# Spray onto another Player -> hurt(damage(hardness)), push, and ChemBody state.
	var target_p := player(c, Vector3(0.0, 2.1, 2.5))
	target_p.active = false
	await step(2)
	p.global_position = Vector3(0.0, 2.1, 0.0)
	await step(2)
	p.look_at_point(target_p.global_position + Vector3.UP * 0.9)
	await step(2)
	p.sprayer.chambers[2].take(Chamber.CAPACITY)
	p.sprayer.chambers[2].fill(Mat.CONCRETE, {"frost": 0.9}, 1)
	check(p.sprayer.spray_once(), "sprayed concrete at target player")
	await wait(0.3)
	check(is_equal_approx(target_p.health, 100.0 - SiphonSprayer.damage(3)),
		"player hit by concrete took damage(3)=15 (hp=%.1f)" % target_p.health)
	check(target_p.velocity.z > 2.0, "player hit by shot was pushed (vz=%.2f)" % target_p.velocity.z)
	check(target_p.chem.frozen > 0.3, "player hit by frost shot gained frozen state (%.2f)" % target_p.chem.frozen)
	target_p.queue_free()
