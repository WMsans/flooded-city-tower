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
	var materials: Array[int] = []

	func id() -> StringName: return &"t_recorder"
	func on_shot(s: Shot) -> void:
		shots += 1
		materials.append(s.material)
	func on_impact(_s: Shot, hit: Dictionary) -> void: impacts.append(hit.kind)
	func on_siphon(pulse: Dictionary) -> void: pulses.append(pulse)
	func on_close_blast(_t: Array) -> void: blasts += 1


class ShotTweaker extends Relic:
	var fn: Callable
	func id() -> StringName: return &"t_tweak"
	func on_shot(s: Shot) -> void: fn.call(s)


func _run() -> void:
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
	check(rec.pulses.size() == 1 and rec.pulses[0].source == &"terrain" and rec.pulses[0].displaced == 0 and rec.pulses[0].gained.has(Mat.FOAM)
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

	print("a dig displaces from a full tank")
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
	var full_gained := p_one.sprayer.siphon_once()
	check(full_gained > 0 and p_one.sprayer.tank.total() == 300
		and p_one.sprayer.tank.amount_of(Mat.TIMBER) == full_gained
		and p_one.sprayer.tank.amount_of(Mat.FOAM) == 300 - full_gained,
		"siphoning onto a full tank takes timber (%d) and displaces foam" % full_gained)
	check(c.world.get_density(Vector3(5.0, 3.2, -4.0)) < timber_dens, "and the ball is dug out of the world")
	check(full_rec.pulses.size() == 1 and full_rec.pulses[0].displaced == full_gained and full_rec.pulses[0].displaced > 0,
		"and on_siphon reports displaced (%s)" % [full_rec.pulses])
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

	empty_tank(p)
	stock(p, Mat.TIMBER, 1, {"temperature": 600.0, "fire_strength": 0.9})
	for _i in 30:
		p.sprayer._physics_process(10.0)
	check(is_equal_approx(float(p.sprayer.tank.state_of(Mat.TIMBER).temperature), 600.0)
		and is_equal_approx(float(p.sprayer.tank.state_of(Mat.TIMBER).fire_strength), 0.9),
		"a burning timber unit held 300 s of _physics_process keeps temperature and fire_strength")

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
	check((p.sprayer._projectiles[-1].shot as Shot).cost == 2 and (p.sprayer._projectiles[-1].shot as Shot).trajectory == &"mortar" and is_equal_approx((p.sprayer._projectiles[-1].shot as Shot).radius, 1.0),
		"at full size, costing the 2 units it took")
	p.sprayer.relics.add(&"wide_coat")
	stock(p, Mat.FOAM, 1)
	check(p.sprayer.spray_once() and p.sprayer.tank.empty(), "wide coat and mortar held together both apply")
	check((p.sprayer._projectiles[-1].shot as Shot).trajectory == &"mortar" and (p.sprayer._projectiles[-1].shot as Shot).veneer,
		"mortar trajectory with veneer flag")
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
	check(p.sprayer.dig_radius() == SiphonSprayer.DIG_CAP, "the dig radius is capped at %.1f m" % SiphonSprayer.DIG_CAP)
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

	print("hands busy while climbing: cannot siphon or spray")
	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 6.0, -7.0)), Vector3(2.5, 4.0, 0.5), Mat.FOAM, true)
	await settle(c.world)
	p.global_position = Vector3(-3.0, 2.1, -5.0)
	p.look_at_point(Vector3(-3.0, 3.5, -6.5))
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(2.0, func() -> bool: return p.state == Player.CLIMB), "player latched onto foam wall")
	await wait(0.3)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	p.look_at_point(p.global_position + Vector3(1.5, 2.5, -1.5))
	await until(3.0, func() -> bool: return p.sprayer._projectiles.is_empty())
	await step(2)
	empty_tank(p)
	check(not p.hands_free(), "hands are busy while climbing")
	p.intent = {"move": Vector2.ZERO, "jump": false, "siphon": true, "spray": false}
	await wait(0.25)
	p.intent = {"move": Vector2.ZERO, "jump": false}
	check(p.state == Player.CLIMB and p.sprayer.tank.total() == 0, "siphoning while CLIMB is blocked (amt=%d)" % p.sprayer.tank.total())

	stock(p, Mat.FOAM, 10)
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
	check(p.state == Player.CLIMB and p.sprayer.tank.total() == amt_before_climb_spray,
		"spraying while CLIMB is blocked (%d -> %d)" % [amt_before_climb_spray, p.sprayer.tank.total()])
	if not climb_hit.is_empty():
		var build_spot: Vector3 = climb_hit.position + climb_hit.normal * 0.25
		check(c.world.get_density(build_spot) <= 0.5, "spraying while CLIMB does not build onto wall (dens=%.2f)" % c.world.get_density(build_spot))
	p.state = Player.WALK
	p.grip = Player.GRIP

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

	# Spray onto another Player -> push and ChemBody state, no damage.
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
	check(is_equal_approx(target_p.health, 100.0),
		"player hit by concrete took no damage (hp=%.1f)" % target_p.health)
	check(target_p.velocity.z > 2.0, "player hit by shot was pushed (vz=%.2f)" % target_p.velocity.z)
	check(target_p.chem.frozen > 0.3, "player hit by frost shot gained frozen state (%.2f)" % target_p.chem.frozen)
	target_p.queue_free()

	# The close blast takes a unit and tells the relics.
	var near := box(Vector3(0.0, 2.6, -1.0), 10.0, Vector3(0.6, 0.6, 0.6))
	await step(4)
	p.global_position = Vector3(0.0, 2.1, 0.2)
	p.look_at_point(near.global_position)
	await step(2)
	empty_tank(p)
	stock(p, Mat.FOAM, 3)
	var blasts_before := rec.blasts
	check(p.sprayer.close_blast() and p.sprayer.tank.total() == 2 and rec.blasts == blasts_before + 1, "a close blast takes a unit and calls on_close_blast")
	near.queue_free()

	print("composable shots")
	var comp := player(c, Vector3(0.0, 2.1, 0.0))
	await step(2)
	comp.look_at_point(comp.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	# mortar only -> one projectile, radius 1.0 (0.5 * 2.0), cost 4
	stock(comp, Mat.FOAM, 10)
	comp.sprayer.relics.add(&"mortar")
	check(comp.sprayer.spray_once() and comp.sprayer._projectiles.size() == 1, "mortar fires one projectile")
	var m_shot := comp.sprayer._projectiles[-1].shot as Shot
	check(m_shot.trajectory == &"mortar" and is_equal_approx(m_shot.radius, 1.0) and m_shot.cost == 4 and comp.sprayer.tank.total() == 6,
		"mortar: radius 1.0, cost 4 (r=%.2f, cost=%d, left=%d)" % [m_shot.radius, m_shot.cost, comp.sprayer.tank.total()])
	# mortar + jet -> cannonball
	comp.sprayer.relics.add(&"jet")
	stock(comp, Mat.FOAM, 10)
	check(comp.sprayer.spray_once(), "mortar + jet fires")
	var cb_shot := comp.sprayer._projectiles[-1].shot as Shot
	check(cb_shot.trajectory == &"cannonball" and is_equal_approx(cb_shot.radius, 1.0)
		and is_equal_approx(cb_shot.speed, 30.0) and is_equal_approx(cb_shot.gravity, 6.0)
		and is_equal_approx(cb_shot.recoil, 2.4), "mortar + jet -> cannonball (%s)" % cb_shot.trajectory)
	comp.queue_free()

	# jet only -> speed 46.8 (26 * 1.8), gravity 3.5
	var jet_p := player(c, Vector3(0.0, 2.1, 0.0))
	await step(2)
	jet_p.look_at_point(jet_p.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	stock(jet_p, Mat.FOAM, 10)
	jet_p.sprayer.relics.add(&"jet")
	check(jet_p.sprayer.spray_once() and jet_p.sprayer._projectiles.size() == 1, "jet fires one projectile")
	var j_shot := jet_p.sprayer._projectiles[-1].shot as Shot
	check(j_shot.trajectory == &"jet" and is_equal_approx(j_shot.speed, 46.8) and is_equal_approx(j_shot.gravity, 3.5),
		"jet: speed 46.8, gravity 3.5 (speed=%.2f, g=%.2f)" % [j_shot.speed, j_shot.gravity])
	jet_p.queue_free()

	# wide_coat -> hitting a wall paints its surface and builds no ball deeper than 0.5 m
	c.world.build_box(Transform3D(Basis(), Vector3(0.0, 3.5, 6.5)), Vector3(2.0, 1.5, 1.0), Mat.CONCRETE, true)
	await settle(c.world)
	var wc_p := player(c, Vector3(0.0, 2.1, 3.0))
	await step(2)
	wc_p.look_at_point(Vector3(0.0, 3.6, 5.5))
	await step(2)
	wc_p.sprayer.relics.add(&"wide_coat")
	stock(wc_p, Mat.GLASS, 10)
	var dens_out := c.world.get_density(Vector3(0.0, 3.6, 4.9))
	check(wc_p.sprayer.spray_once(), "wide_coat projectile fired at wall")
	check(await until(1.0, func() -> bool: return wc_p.sprayer._projectiles.is_empty()), "wide_coat projectile landed")
	await settle(c.world)
	var wc_hit: Dictionary = c.world.raycast(wc_p.camera.global_position, -wc_p.camera.global_basis.z, 5.0)
	check(not wc_hit.is_empty() and int(wc_hit.material) == Mat.GLASS, "wide_coat painted wall surface Mat.GLASS (%s)" % [wc_hit.get("material", -1)])
	check(c.world.get_density(Vector3(0.0, 3.6, 4.9)) < 0.1 and is_equal_approx(c.world.get_density(Vector3(0.0, 3.6, 4.9)), dens_out),
		"wide_coat built no ball deeper than 0.5 m")
	wc_p.queue_free()

	# shot.pellets = 5 -> 5 projectiles in flight after one pull
	var pel_p := player(c, Vector3(0.0, 2.1, 0.0))
	await step(2)
	pel_p.look_at_point(pel_p.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	var tw5 := ShotTweaker.new()
	tw5.fn = func(s: Shot) -> void: s.pellets = 5
	pel_p.sprayer.relics.add_relic(tw5)
	stock(pel_p, Mat.STEEL, 10)
	check(pel_p.sprayer.spray_once() and pel_p.sprayer._projectiles.size() == 5,
		"pellets = 5 puts 5 projectiles in flight (%d)" % pel_p.sprayer._projectiles.size())
	pel_p.queue_free()

	# pellets 10 + echoes 2 -> at most 18 ever in flight from one pull
	var cap_p := player(c, Vector3(0.0, 2.1, 0.0))
	await step(2)
	cap_p.look_at_point(cap_p.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	var tw_cap := ShotTweaker.new()
	tw_cap.fn = func(s: Shot) -> void:
		s.pellets = 10
		s.echoes = 2
	cap_p.sprayer.relics.add_relic(tw_cap)
	stock(cap_p, Mat.STEEL, 10)
	check(cap_p.sprayer.spray_once(), "pellets 10 + echoes 2 fired")
	var first_pellet_r := (cap_p.sprayer._projectiles[0].shot as Shot).radius
	var peak := cap_p.sprayer._projectiles.size()
	var seen_nodes := {}
	for pr: Dictionary in cap_p.sprayer._projectiles:
		seen_nodes[pr.node] = true
	await until(0.5, func() -> bool:
		peak = maxi(peak, cap_p.sprayer._projectiles.size())
		for pr: Dictionary in cap_p.sprayer._projectiles:
			seen_nodes[pr.node] = true
		return false)
	check(peak <= Shot.MAX_PROJECTILES and seen_nodes.size() <= Shot.MAX_PROJECTILES and seen_nodes.size() == 18,
		"pellets 10 + echoes 2 capped at 18 (peak=%d, total=%d)" % [peak, seen_nodes.size()])
	check(first_pellet_r > 0.5 * 0.7,
		"excess pellets increased per-pellet radius (%.3f > 0.35)" % first_pellet_r)
	cap_p.queue_free()

	# bounces 1 at a wall at 45 deg -> two builds (one at the wall, one where it lands)
	c.world.build_box(Transform3D(Basis(), Vector3(20.0, 10.5, -17.0)), Vector3(5.0, 0.5, 6.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(24.0, 13.0, -16.0)), Vector3(0.5, 3.0, 6.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(20.0, 13.0, -12.5)), Vector3(5.0, 3.0, 0.5), Mat.CONCRETE, true)
	await settle(c.world)
	var b_p := player(c, Vector3(20.5, 11.1, -19.0))
	await step(2)
	b_p.look_at_point(Vector3(23.5, 12.7, -16.0))
	await step(2)
	var tw_b := ShotTweaker.new()
	tw_b.fn = func(s: Shot) -> void: s.bounces = 1
	b_p.sprayer.relics.add_relic(tw_b)
	stock(b_p, Mat.TIMBER, 10)
	var b_edits: Array[AABB] = []
	var b_conn := func(aabb: AABB, _r: Dictionary) -> void: b_edits.append(aabb)
	c.world.terrain_edited.connect(b_conn)
	check(b_p.sprayer.spray_once(), "bouncing shot fired at 45 deg wall")
	check(await until(1.5, func() -> bool: return b_p.sprayer._projectiles.is_empty()), "bouncing shot finished")
	await settle(c.world)
	c.world.terrain_edited.disconnect(b_conn)
	check(b_edits.size() == 2, "bounces = 1 produced two builds (%d)" % b_edits.size())
	if b_edits.size() == 2:
		check(c.built.has(b_edits[0].get_center()) and c.built.has(b_edits[1].get_center()),
			"Built.mark recorded both bounce and landing builds")
	b_p.queue_free()

	# ribbon_len 8 over a gap -> solid at the midpoint of the gap after the shot lands
	c.world.build_box(Transform3D(Basis(), Vector3(-24.0, 9.5, -24.0)), Vector3(2.0, 0.5, 2.0), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-13.5, 11.0, -24.0)), Vector3(0.5, 2.5, 2.5), Mat.CONCRETE, true)
	await settle(c.world)
	var r_p := player(c, Vector3(-23.0, 10.1, -24.0))
	await step(2)
	r_p.look_at_point(Vector3(-14.0, 11.8, -24.0))
	await step(2)
	var tw_r := ShotTweaker.new()
	tw_r.fn = func(s: Shot) -> void: s.ribbon_len = 8.0
	r_p.sprayer.relics.add_relic(tw_r)
	stock(r_p, Mat.TIMBER, 30)
	check(r_p.sprayer.spray_once(), "ribbon shot fired across 8 m gap")
	check(await until(1.5, func() -> bool: return r_p.sprayer._projectiles.is_empty()), "ribbon shot landed")
	await settle(c.world)
	var mid_solid := false
	for dy in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		if c.world.get_density(Vector3(-18.0, 11.6 + dy, -24.0)) > 0.5:
			mid_solid = true
			break
	check(mid_solid, "ribbon_len 8 left solid voxels at gap midpoint")
	# Low-tank ribbon safety: stops cleanly when tank empties (aim into open air away from previous ribbon)
	empty_tank(r_p)
	stock(r_p, Mat.TIMBER, 3)
	r_p.look_at_point(r_p.camera.global_position + Vector3(0.0, 2.0, 10.0))
	await step(2)
	check(r_p.sprayer.spray_once(), "low-tank ribbon shot fired")
	check(await until(3.0, func() -> bool: return r_p.sprayer._projectiles.is_empty()), "low-tank ribbon finished without crash")
	check(r_p.sprayer.tank.total() == 0, "low-tank ribbon emptied tank cleanly (%d)" % r_p.sprayer.tank.total())
	r_p.queue_free()

	print("soft caps with overflow")
	var sc := player(c, Vector3(0.0, 2.1, 0.0))
	await step(2)
	sc.look_at_point(sc.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	for _i in 30:
		sc.sprayer.relics.add(&"wide_bore")
	check(is_equal_approx(sc.sprayer.dig_radius(), 5.5) and sc.sprayer.dig_yield() > 1.0,
		"30 Wide Bore: dig_radius == 5.5 (%.2f) and dig_yield > 1.0 (%.2f)" % [sc.sprayer.dig_radius(), sc.sprayer.dig_yield()])
	for _i in 40:
		sc.sprayer.relics.add(&"heavy_shot")
	stock(sc, Mat.FOAM, 10)
	check(sc.sprayer.spray_once(), "40 Heavy Shot fired")
	var hs_shot := sc.sprayer._projectiles[-1].shot as Shot
	check(is_equal_approx(hs_shot.radius, 3.5) and sc.sprayer.shot_efficiency() > 1.0,
		"40 Heavy Shot: fired radius == 3.5 (%.2f), shot_efficiency > 1.0 (%.2f)" % [hs_shot.radius, sc.sprayer.shot_efficiency()])
	for _i in 25:
		sc.sprayer.relics.add(&"long_reach")
	check(is_equal_approx(sc.sprayer.reach(), 28.0), "25 Long Reach: reach == 28.0 (%.2f)" % sc.sprayer.reach())

	# dig_yield multiplies units stored per pulse
	sc.sprayer.relics.reset()
	c.world.build_box(Transform3D(Basis(), Vector3(-30.0, 3.0, 0.0)), Vector3(1.0, 1.0, 1.0), Mat.FOAM, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-30.0, 3.0, 20.0)), Vector3(1.0, 1.0, 1.0), Mat.FOAM, true)
	await settle(c.world)
	for _i in 2:
		sc.sprayer.relics.add(&"deep_tank")
	for _i in 12:
		sc.sprayer.relics.add(&"wide_bore") # 1.0 * (1 + 0.2 * 12) = 3.4 < 5.5 -> dig_yield == 1.0
	sc.global_position = Vector3(-27.0, 2.1, 0.0)
	await step(2)
	sc.look_at_point(Vector3(-30.0, 3.0, 0.0))
	await step(2)
	empty_tank(sc)
	var base_gained := sc.sprayer.siphon_once()
	for _i in 18:
		sc.sprayer.relics.add(&"wide_bore") # 30 total -> raw 7.0, dig_radius capped at 5.5, dig_yield ~ 2.06
	sc.global_position = Vector3(-27.0, 2.1, 20.0)
	await step(2)
	sc.look_at_point(Vector3(-30.0, 3.0, 20.0))
	await step(2)
	empty_tank(sc)
	var yield_gained := sc.sprayer.siphon_once()
	check(base_gained > 0 and yield_gained > base_gained * 2,
		"dig_yield multiplied units stored (%d -> %d)" % [base_gained, yield_gained])

	# shot_efficiency divides mortar shot cost, clamped to min 1 unit
	sc.sprayer.relics.reset()
	sc.sprayer.relics.add(&"mortar")
	for _i in 30:
		sc.sprayer.relics.add(&"heavy_shot") # mortar radius 1.0 * (1 + 0.18 * 30) = 6.4 -> eff 1.829 -> cost 4 -> 2
	sc.look_at_point(sc.camera.global_position + Vector3(0.0, 20.0, -10.0))
	await step(2)
	empty_tank(sc)
	stock(sc, Mat.FOAM, 10)
	check(sc.sprayer.spray_once(), "30 Heavy Shot + Mortar fired")
	var mid_shot := sc.sprayer._projectiles[-1].shot as Shot
	check(is_equal_approx(mid_shot.radius, 3.5) and mid_shot.cost == 2 and sc.sprayer.tank.total() == 8,
		"30 Heavy Shot + Mortar: radius 3.5, cost halved to 2 (r=%.2f, cost=%d, left=%d)" % [mid_shot.radius, mid_shot.cost, sc.sprayer.tank.total()])
	for _i in 20:
		sc.sprayer.relics.add(&"heavy_shot") # 50 total -> raw 10.0 -> eff 2.857 -> cost min 1
	empty_tank(sc)
	stock(sc, Mat.FOAM, 10)
	check(sc.sprayer.spray_once(), "50 Heavy Shot + Mortar fired")
	var max_shot := sc.sprayer._projectiles[-1].shot as Shot
	check(is_equal_approx(max_shot.radius, 3.5) and max_shot.cost == 1 and sc.sprayer.tank.total() == 9,
		"50 Heavy Shot + Mortar: radius 3.5, cost min 1 (r=%.2f, cost=%d, left=%d)" % [max_shot.radius, max_shot.cost, sc.sprayer.tank.total()])
	sc.queue_free()
