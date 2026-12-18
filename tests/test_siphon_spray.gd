# tests/run.sh siphon_spray
# The Siphon-Sprayer and its one tank: debris/fragment/terrain/flood siphoning, a dig that never needs room, mixed
# spray, shots that fire with what is left, state-carrying spray, combat, self-guard, relic stats and hooks.
extends TestLib

var c: CityWorld


## Records what the relic hooks are called with.
class Recorder extends Relic:
	var shots := 0
	var impacts: Array[StringName] = []
	var pulses: Array[Dictionary] = []
	var blasts := 0
	var kills := 0
	var materials: Array[int] = []

	func id() -> StringName: return &"t_recorder"
	func on_shot(s: Shot) -> void:
		shots += 1
		materials.append(s.material)
	func on_impact(_s: Shot, hit: Dictionary) -> void: impacts.append(hit.kind)
	func on_siphon(pulse: Dictionary) -> void: pulses.append(pulse)
	func on_close_blast(_t: Array) -> void: blasts += 1
	func on_kill(_m: Mutant) -> void: kills += 1


func _climber_at(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = at
	return k


func _run() -> void:
	check(SiphonSprayer.damage(0) == 0.0 and SiphonSprayer.damage(1) == 0.0 and SiphonSprayer.damage(2) == 5.0
		and SiphonSprayer.damage(3) == 15.0 and SiphonSprayer.damage(4) == 30.0 and SiphonSprayer.damage(5) == 60.0,
		"SiphonSprayer.damage matches hardness table")

	c = await city()

	print("the base sprayer")
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.FOAM, true)
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(5.0, 3.0, -5.0)), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-5.0, 3.0, 4.0)), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	c.world.build_box(Transform3D(Basis(), Vector3(5.0, 3.5, 4.0)), Vector3(1.0, 1.5, 1.5), Mat.ROCK, true)
	await settle(c.world)

	var p := player(c, Vector3(-5.0, 2.1, -1.5))
	await step(4)
	var rec := Recorder.new()
	p.sprayer.relics.add_relic(rec)
	check(p.sprayer is SiphonSprayer and p.sprayer.tank.empty() and p.sprayer.tank.capacity == 300, "an empty tank of 300")
	check(p.sprayer.dig_radius() == 1.0 and p.sprayer.carve_hardness() == 1 and p.sprayer.reach() == 4.0 and p.sprayer.water_units() == 8,
		"base: dig radius 1 m, hardness 1, reach 4 m, 8 units of water a pulse")
	check(not p.sprayer.spray_once() and not p.sprayer.close_blast() and rec.shots == 0, "an empty tank cannot fire or blast, and says nothing")

	p.look_at_point(Vector3(-5.0, 3.2, -4.0))
	await step(2)
	var foam_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, p.sprayer.reach())
	check(not foam_hit.is_empty(), "the foam wall is within reach")
	var foam_dens_before: float = c.world.get_density(foam_hit.position)
	var gained := p.sprayer.siphon_once()
	check(gained >= 3 and p.sprayer.tank.amount_of(Mat.FOAM) == gained, "one pulse on foam digs a ball of it (%d units)" % gained)
	check(c.world.get_density(foam_hit.position) < foam_dens_before, "foam density at the hit drops")
	check(rec.pulses.size() == 1 and rec.pulses[0].source == &"terrain" and rec.pulses[0].lost == 0 and rec.pulses[0].gained.has(Mat.FOAM)
		and rec.pulses[0].removed.has(Mat.FOAM), "on_siphon reports the dig (%s)" % [rec.pulses[0].keys()])

	empty_tank(p)
	p.global_position = Vector3(0.0, 2.1, -1.5)
	await step(2)
	p.look_at_point(Vector3(0.0, 3.2, -4.0))
	await step(2)
	var conc_dens_before: float = c.world.get_density(Vector3(0.0, 3.2, -4.0))
	check(p.sprayer.siphon_once() == 0 and p.sprayer.tank.empty(), "concrete is too hard for hardness 1: nothing taken")
	check(is_equal_approx(c.world.get_density(Vector3(0.0, 3.2, -4.0)), conc_dens_before), "concrete density unchanged")
	p.sprayer.relics.add(&"intake")
	p.sprayer.relics.add(&"intake")
	check(p.sprayer.carve_hardness() == 3, "two intakes: hardness 3")
	check(p.sprayer.siphon_once() + p.sprayer.siphon_once() > 0 and p.sprayer.tank.dominant() in [Mat.CONCRETE, Mat.BROKEN_CONCRETE],
		"at hardness 3 it digs concrete (or, once into it, the broken concrete inside)")
	p.sprayer.relics.reset()
	p.sprayer.relics.add_relic(rec)

	print("a dig never needs room")
	var p_one := player(c, Vector3(5.0, 2.1, -1.5))
	p_one.sprayer.relics.add(&"intake")
	var full_rec := Recorder.new()
	p_one.sprayer.relics.add_relic(full_rec)
	await step(2)
	p_one.look_at_point(Vector3(5.0, 3.2, -4.0))
	await step(2)
	var timber_dens: float = c.world.get_density(Vector3(5.0, 3.2, -4.0))
	stock(p_one, Mat.FOAM, 300)
	check(p_one.sprayer.tank.room() == 0, "a full tank")
	check(p_one.sprayer.siphon_once() == 0 and p_one.sprayer.tank.total() == 300 and p_one.sprayer.tank.amount_of(Mat.FOAM) == 300,
		"nothing more goes in")
	check(c.world.get_density(Vector3(5.0, 3.2, -4.0)) < timber_dens, "but the ball is still dug out of the world")
	check(full_rec.pulses.size() == 1 and full_rec.pulses[0].lost > 0, "and the units that did not fit are lost (%s)" % [full_rec.pulses])
	p_one.queue_free()

	print("burning timber siphon -> spray onto rock wall")
	p.sprayer.relics.add(&"intake")
	var burn_at := Vector3(-4.2, 3.2, 4.0)
	c.world.add_element_sphere(Vector3(-5.0, 3.2, 4.0), 1.8, {"temperature": 600.0, "fire_strength": 1.0}, 3.0, 10.0)
	check(await until(4.0, func() -> bool: return c.world.get_chemistry(burn_at).get("burning", false)), "timber wall ignited")
	p.global_position = Vector3(-1.5, 2.1, 4.0)
	await step(2)
	for spot: Vector3 in [burn_at, burn_at + Vector3(0, 0.6, 0.6)]:
		p.look_at_point(spot)
		await step(2)
		for i in 4:
			p.sprayer.step(0.3, true, false)
	check(p.sprayer.tank.amount_of(Mat.TIMBER) >= 3, "siphoned burning timber (%d)" % p.sprayer.tank.amount_of(Mat.TIMBER))
	check(float(p.sprayer.tank.state_of(Mat.TIMBER).get(&"fire_strength", 0.0)) > 0.3,
		"burning timber carries fire_strength > 0.3 (%.2f)" % float(p.sprayer.tank.state_of(Mat.TIMBER).get(&"fire_strength", 0.0)))
	for m: int in p.sprayer.tank.held.keys():
		if m != Mat.TIMBER:
			p.sprayer.tank.held.erase(m)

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
	check(rec.impacts.has(&"terrain"), "on_impact saw the shot land on terrain (%s)" % [rec.impacts])

	print("flood siphon and water spray")
	empty_tank(p)
	c.flood.level = 1.0
	p.global_position = Vector3(7.5, 2.1, 0.0)
	await step(2)
	p.look_at_point(Vector3(9.0, 1.0, 0.0))
	await step(2)
	var water_pulse := p.sprayer.siphon_once()
	check(water_pulse == p.sprayer.water_units() and p.sprayer.tank.amount_of(Mat.WATER) == 8, "a pulse on the sea takes the units of its dig ball (%d)" % water_pulse)
	p.sprayer.step(0.5, true, false)
	check(p.sprayer.tank.amount_of(Mat.WATER) >= 16, "holding siphon continues filling flood water")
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
	var gun_rec := Recorder.new()
	gunner.sprayer.relics.add_relic(gun_rec)
	c.world.build_box(Transform3D(Basis(), Vector3(4.5, 3.0, 6.2)), Vector3(0.4, 1.5, 1.5), Mat.CONCRETE, true)
	await settle(c.world)
	var k := _climber_at(Vector3(1.5, 2.7, 6.2))
	await wait(0.8)
	stock(gunner, Mat.FOAM, 1, {"oil": 1.0})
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
	check(gun_rec.impacts.has(&"mutant"), "on_impact saw it land on a mutant (%s)" % [gun_rec.impacts])
	await wait(0.6)
	stock(gunner, Mat.STEEL, 1)
	gunner.look_at_point(k.global_position + Vector3.UP * 0.3)
	await step(2)
	check(gunner.sprayer.spray_once(), "steel shot away")
	check(await until(1.0, func() -> bool: return k.mode == Climber.DEAD), "steel shot deals damage(5)=60 and kills climber")
	check(gun_rec.kills == 1, "on_kill fired for a mutant that died within 40 m (%d)" % gun_rec.kills)
	var far_k := _climber_at(Vector3(150.0, 2.7, 6.2))
	await step(2)
	far_k.hurt(1000.0, &"test")
	await step(3)
	check(gun_rec.kills == 1, "and not for one that died 150 m away")
	gunner.queue_free()

	print("a shot does not fill the screen")
	empty_tank(p)
	stock(p, Mat.FOAM, 1)
	p.look_at_point(p.camera.global_position + Vector3(0, 10, 20))
	await step(2)
	check(p.sprayer.spray_once(), "a shot into the sky")
	var shot: MeshInstance3D = p.sprayer._projectiles[-1].node
	check(shot.scale.x < 0.1, "small while it is at the eye (%.2f)" % shot.scale.x)
	await wait(0.4)
	check(is_equal_approx(shot.scale.x, 1.0), "and its own size once away (%.2f)" % shot.scale.x)
	stock(p, Mat.FOAM, 1)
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

	print("a mix sprays as a mix")
	empty_tank(p)
	stock(p, Mat.FOAM, 30)
	stock(p, Mat.CONCRETE, 10)
	p.look_at_point(p.camera.global_position + Vector3(0, 10, 20))
	await step(2)
	rec.materials.clear()
	for i in 20:
		p.sprayer.spray_once()
	var foam_shots := rec.materials.count(Mat.FOAM)
	check(p.sprayer.tank.total() == 20 and foam_shots > rec.materials.count(Mat.CONCRETE) and rec.materials.count(Mat.CONCRETE) > 0,
		"20 shots from 30 foam + 10 concrete take 20 units, mostly foam, some concrete (%d foam)" % foam_shots)

	print("a shot fires with what is left")
	empty_tank(p)
	p.sprayer.relics.add(&"mortar")
	stock(p, Mat.FOAM, 2)
	check(p.sprayer.spray_once() and p.sprayer.tank.empty(), "a cost-4 mortar glob fires from 2 units and takes them both")
	check((p.sprayer._projectiles[-1].shot as Shot).cost == 2 and (p.sprayer._projectiles[-1].shot as Shot).delivery == &"glob" and (p.sprayer._projectiles[-1].shot as Shot).radius == 1.1,
		"at full size, costing the 2 units it took")
	p.sprayer.relics.add(&"wide_coat")
	stock(p, Mat.FOAM, 1)
	check(p.sprayer.spray_once() and p.sprayer.tank.empty(), "wide coat then mortar held: the last delivery wins and fires (glob)")
	check((p.sprayer._projectiles[-1].shot as Shot).delivery == &"glob", "a glob, not a cone")
	p.sprayer.relics.reset()
	p.sprayer.relics.add_relic(rec)
	p.sprayer.relics.add(&"mortar")
	empty_tank(p)
	stock(p, Mat.FOAM, 1)
	p.global_position = Vector3(0.0, 2.1, 1.0)
	await step(2)
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	p.sprayer.spray_once()
	await wait(0.3)
	check(p.sprayer.tank.total() <= 1, "a short mortar shot refunded by the self-guard puts back what it took, no more (%d)" % p.sprayer.tank.total())
	p.sprayer.relics.reset()
	p.sprayer.relics.add_relic(rec)

	print("relic stats")
	for i in 40:
		p.sprayer.relics.add(&"deep_tank")
	await step(2)
	check(p.sprayer.tank.capacity == 300 * (1 << 40), "40 deep tanks: the capacity is exact (%d)" % p.sprayer.tank.capacity)
	for i in 40:
		p.sprayer.relics.add(&"wide_bore")
	check(p.sprayer.dig_radius() == SiphonSprayer.MAX_DIG_RADIUS, "the dig radius is capped at %d m" % SiphonSprayer.MAX_DIG_RADIUS)
	for i in 20:
		p.sprayer.relics.add(&"deep_tank") # 60 stacks in all: 300 * 2^60 is past a 64-bit integer
	await step(2)
	check(p.sprayer.tank.capacity > 0 and p.sprayer.tank.room() > 0 and Num.short(p.sprayer.tank.capacity).ends_with("B"),
		"60 deep tanks: the capacity stays a positive number (%d)" % p.sprayer.tank.capacity)
	p.sprayer.relics.reset()
	p.sprayer.relics.add_relic(rec)
	await step(2)
	check(p.sprayer.tank.capacity == 300, "no relics, 300 again")
	for i in 4:
		p.sprayer.relics.add(&"intake")
	check(p.sprayer.carve_hardness() == 5, "four intakes reach hardness 5")
	p.sprayer.relics.reset()
	p.sprayer.relics.add_relic(rec)

	print("self-guard")
	empty_tank(p)
	p.global_position = Vector3(0.0, 2.1, 1.0)
	await step(2)
	stock(p, Mat.FOAM, 5)
	p.look_at_point(p.global_position + Vector3(0.0, 0.0, -0.05))
	await step(2)
	p.sprayer.spray_once()
	await wait(0.3)
	check(p.sprayer.tank.total() == 5, "self-guard refunds shot at feet (%d == 5)" % p.sprayer.tank.total())

	print("debris siphon")
	var shard := c.debris.spawn_piece(Vector3(-2.0, 2.5, 2.0), Mat.STEEL)
	await step(4)
	empty_tank(p)
	p.global_position = Vector3(-2.0, 2.1, 0.0)
	await step(2)
	p.look_at_point(shard.global_position)
	await step(2)
	check(p.sprayer.siphon_once() == 1 and p.sprayer.tank.amount_of(Mat.STEEL) == 1, "siphoning TerrainDebris shard takes 1 unit")
	await step(2)
	check(not is_instance_valid(shard), "siphoned shard is freed")

	print("fragment freed mid-hold")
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
	empty_tank(p)
	p.global_position = Vector3(2.0, 2.1, -0.5)
	await step(2)
	p.look_at_point(Vector3(2.0, 3.6, 1.5))
	await step(2)
	var drawn := func() -> float: return p.sprayer.tank.total() + float(p.sprayer.tank.carry.get(Mat.FOAM, 0.0))
	p.sprayer.step(0.0, true, false)
	var amt_after_a: float = drawn.call()
	check(amt_after_a > 0.0 and p.sprayer.tank.dominant() == Mat.FOAM, "first step siphoned frag_a (%.2f)" % amt_after_a)
	if is_instance_valid(frag_a):
		frag_a.queue_free()
	p.sprayer.step(0.25, true, false)
	check(drawn.call() > amt_after_a, "second step after queue_free keeps working on frag_b (%.2f -> %.2f)" % [amt_after_a, drawn.call()])
	if is_instance_valid(frag_b):
		frag_b.queue_free()

	print("siphon and spray while climbing")
	empty_tank(p)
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
	check(p.state == Player.CLIMB and p.sprayer.tank.amount_of(Mat.FOAM) > 0, "siphoning while CLIMB works (amt=%d)" % p.sprayer.tank.total())

	var spray_target := Vector3(-4.8, p.global_position.y + 1.65, -6.5)
	p.look_at_point(spray_target)
	await step(2)
	var climb_hit: Dictionary = c.world.raycast(p.camera.global_position, -p.camera.global_basis.z, 8.0)
	var amt_before_climb_spray := p.sprayer.tank.total()
	p.intent = {"move": Vector2.ZERO, "jump": false, "siphon": false, "spray": true}
	await step(2)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(0.5)
	await settle(c.world)
	check(p.state == Player.CLIMB and p.sprayer.tank.total() < amt_before_climb_spray,
		"spraying while CLIMB spends the tank (%d -> %d)" % [amt_before_climb_spray, p.sprayer.tank.total()])
	if not climb_hit.is_empty():
		var build_spot: Vector3 = climb_hit.position + climb_hit.normal * 0.25
		check(c.world.get_density(build_spot) > 0.5, "spraying while CLIMB builds onto wall (dens=%.2f)" % c.world.get_density(build_spot))

	print("input actions, fragment spray, player hit, close blast")
	for act: StringName in [&"siphon", &"spray", &"interact"]:
		check(InputMap.has_action(act), "InputMap has %s" % act)
	for gone: StringName in [&"chamber_1", &"chamber_2", &"chamber_3", &"chamber_next", &"chamber_prev", &"nozzle_cycle", &"vent",
			&"primary", &"secondary", &"scroll_up", &"scroll_down"]:
		check(not InputMap.has_action(gone), "InputMap has no %s" % gone)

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
		empty_tank(p)
		stock(p, Mat.TIMBER, 2, {"oil": 1.0})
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
	empty_tank(p)
	stock(p, Mat.CONCRETE, 1, {"frost": 0.9})
	check(p.sprayer.spray_once(), "sprayed concrete at target player")
	await wait(0.3)
	check(is_equal_approx(target_p.health, 100.0 - SiphonSprayer.damage(3)),
		"player hit by concrete took damage(3)=15 (hp=%.1f)" % target_p.health)
	check(target_p.velocity.z > 2.0, "player hit by shot was pushed (vz=%.2f)" % target_p.velocity.z)
	check(target_p.chem.frozen > 0.3, "player hit by frost shot gained frozen state (%.2f)" % target_p.chem.frozen)
	target_p.queue_free()

	# The close blast takes a unit and tells the relics.
	var near := _climber_at(Vector3(0.0, 2.1, -1.0))
	await step(4)
	p.global_position = Vector3(0.0, 2.1, 0.2)
	p.look_at_point(near.global_position + Vector3.UP * 0.9)
	await step(2)
	empty_tank(p)
	stock(p, Mat.FOAM, 3)
	var blasts_before := rec.blasts
	check(p.sprayer.close_blast() and p.sprayer.tank.total() == 2 and rec.blasts == blasts_before + 1, "a close blast takes a unit and calls on_close_blast")
