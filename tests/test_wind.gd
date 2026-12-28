# tests/run.sh wind
# Wind: a cone that pushes light things and carries the other elements with it: fire leaps downwind, wet things dry
# and spray wets what is downwind, frost reaches further, dust rises off rubble.
extends TestLib

var c: CityWorld


## A wind cone at `at`, blowing along `dir`.
func wind(at: Vector3, dir: Vector3, carry := {}) -> WindCone:
	var w := WindCone.new()
	w.carry = carry
	_root.add_child(w)
	w.global_transform = Transform3D(Basis.looking_at(dir), at)
	w.blowing = true
	return w


func piece(material: int, at: Vector3, half := Vector3(0.5, 0.5, 0.5)) -> RigidBody3D:
	var spot := Vector3(-6, 2.0 + half.y + 0.25, 6)
	c.world.build_box(Transform3D(Basis(), spot), half + Vector3(0.25, 0.25, 0.25), material, true)
	await settle(c.world)
	var p := c.bodies.tear_box(Transform3D(Basis(), spot), half, 250)
	c.world.dig_box(Transform3D(Basis(), spot), half + Vector3(0.5, 0.5, 0.5), 250, true)
	p.global_position = at
	return p


func burning(at: Vector3) -> bool:
	return c.world.get_chemistry(at).burning


## Records where each shot landed.
class Landing extends Relic:
	var at := Vector3.ZERO
	var hits := 0

	func id() -> StringName: return &"t_landing"

	func on_impact(_s: Shot, hit: Dictionary) -> void:
		at = hit.position
		hits += 1


func _run() -> void:
	c = await city()
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)
	await settle(c.world)

	print("pushing")
	var foam := await piece(Mat.FOAM, Vector3(-4, 2.6, -6))
	var steel := await piece(Mat.STEEL, Vector3(-4, 2.6, -3))
	await rest([foam, steel], 3.0)
	var foam_at := foam.global_position
	var steel_at := steel.global_position
	var w := wind(Vector3(-6, 2.6, -4.5), Vector3.RIGHT)
	w.angle = 40.0
	await wait(2.5)
	check(foam.global_position.distance_to(foam_at) > 5.0, "foam is blown away (%.1f m)" % foam.global_position.distance_to(foam_at))
	check(steel.global_position.distance_to(steel_at) < 0.1, "steel stays (%.2f m)" % steel.global_position.distance_to(steel_at))
	w.queue_free()
	foam.queue_free()
	steel.queue_free()

	print("fire")
	# a burning pad between two others, 1.5 m off each side: only the downwind one catches
	for x in [-3.0, 0.0, 3.0]:
		c.world.build_box(Transform3D(Basis(), Vector3(x, 2.5, -7)), Vector3(0.75, 0.5, 1), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(Vector3(0, 3.0, -7), 0.6, {"temperature": 600.0, "fire_strength": 1.0}, 0.3)
	check(await until(2.0, func() -> bool: return burning(Vector3(0, 2.9, -7))), "the middle pad burns")
	w = wind(Vector3(-1.2, 3.3, -7), Vector3.RIGHT)
	check(await until(6.0, func() -> bool: return burning(Vector3(2.6, 2.9, -7))), "its fire leaps the gap downwind")
	check(not burning(Vector3(-2.6, 2.9, -7)), "not upwind")
	w.queue_free()
	c.world.build_box(Transform3D(Basis(), Vector3(6, 2.5, -7)), Vector3(0.5, 0.5, 1), Mat.CHAR, true)
	c.world.build_box(Transform3D(Basis(), Vector3(7.6, 2.5, -7)), Vector3(0.4, 0.5, 1), Mat.TIMBER, true)
	await settle(c.world)
	c.world.add_element_sphere(Vector3(6, 3.0, -7), 0.6, {"temperature": 600.0, "fire_strength": 1.0}, 0.3)
	check(await until(2.0, func() -> bool: return burning(Vector3(6, 2.9, -7))), "char burns")
	w = wind(Vector3(5, 3.3, -7), Vector3.RIGHT)
	check(await until(6.0, func() -> bool: return burning(Vector3(7.6, 2.9, -7))), "embers off burning char light timber downwind")
	w.queue_free()
	for x in [-6.0, -3.0]:
		c.world.build_box(Transform3D(Basis(), Vector3(x, 2.5, 7.5)), Vector3(0.5, 0.5, 0.5), Mat.STEEL, true)
	await settle(c.world)
	for x in [-6.0, -3.0]:
		c.world.add_element_sphere(Vector3(x, 2.9, 7.5), 0.8, {"temperature": 300.0}, 0.5, 8.0)
	await wait(0.6)
	w = wind(Vector3(-7, 3.3, 7.5), Vector3.RIGHT)
	w.length = 2.5
	await wait(3.0)
	var blown: float = c.world.get_chemistry(Vector3(-6, 2.9, 7.5)).temperature
	var calm: float = c.world.get_chemistry(Vector3(-3, 2.9, 7.5)).temperature
	check(blown < calm - 20.0, "wind cools hot steel (%.0f, against %.0f in still air)" % [blown, calm])
	w.queue_free()

	print("water and frost")
	c.world.build_box(Transform3D(Basis(), Vector3(5, 2.25, -4)), Vector3(1, 0.25, 1), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(5, 2.25, 4)), Vector3(1, 0.25, 1), Mat.CONCRETE, true)
	await settle(c.world)
	c.world.add_element_sphere(Vector3(5, 2.4, -4), 1.2, {"wetness": 1.0}, 1.0, 8.0)
	await wait(1.2)
	w = wind(Vector3(3, 3.0, -4), Vector3.RIGHT)
	var wet0: float = c.world.get_chemistry(Vector3(5, 2.4, -4)).wetness
	await wait(3.0)
	check(c.world.get_chemistry(Vector3(5, 2.4, -4)).wetness < wet0 - 0.3, "wind dries what it blows over (%.2f then %.2f)" % [wet0, c.world.get_chemistry(Vector3(5, 2.4, -4)).wetness])
	w.queue_free()
	w = wind(Vector3(2, 3.0, 4), Vector3.RIGHT, {"wetness": 1.0})
	await wait(2.0)
	check(c.world.get_chemistry(Vector3(5, 2.4, 4)).wetness > 0.5, "a spray in the wind wets what is 3 m downwind")
	w.queue_free()
	c.world.build_box(Transform3D(Basis(), Vector3(-2, 2.25, 6.5)), Vector3(6, 0.25, 0.5), Mat.STEEL, true)
	await settle(c.world)
	w = wind(Vector3(-8, 3.0, 6.5), Vector3.RIGHT, {"temperature": -60.0})
	var plain := wind(Vector3(-8, 3.0, 6.5) + Vector3(0, 0, -100), Vector3.RIGHT) # its reach without help, out of the way
	await wait(4.0)
	var cold_to := 0.0
	for i in range(1, 25):
		if c.world.get_chemistry(Vector3(-8 + i * 0.5, 2.4, 6.5)).temperature < 0.0:
			cold_to = i * 0.5
	check(cold_to >= w.length * 1.4, "frost in the wind reaches half as far again (%.1f m of a %.0f m cone)" % [cold_to, w.length])
	w.queue_free()
	plain.queue_free()

	print("dust")
	c.world.build_box(Transform3D(Basis(), Vector3(4, 2.25, 0)), Vector3(1, 0.25, 1), Mat.RUBBLE, true)
	await settle(c.world)
	w = wind(Vector3(2, 3.0, 0), Vector3.RIGHT)
	check(await until(2.0, func() -> bool: return Haze.blocks(Vector3(4, 3.5, -3), Vector3(4, 3.5, 3))), "wind over rubble raises dust that blocks sight")
	w.queue_free()

	await _leeward()


func _leeward() -> void:
	print("leeward shelter and shot deflection")
	var clock := RunClock.new()
	clock.flood = c.flood
	clock.night = 2
	_root.add_child(clock)
	var weather := Weather.new()
	weather.city = c
	weather.clock = clock
	_root.add_child(weather)
	await step(2)
	var wind_front: Array[StringName] = [&"wind"]
	var calm: Array[StringName] = []
	weather.tonight = calm
	c.flood.level = 6.0 - Weather.ALTITUDE_FULL # full strength at the pad
	c.world.build_box(Transform3D(Basis(), Vector3(0, 5.5, 0)), Vector3(8, 0.5, 8), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), Vector3(-2.0, 8.0, 4.0)), Vector3(0.5, 2.0, 1.5), Mat.CONCRETE, true) # 4 m wall
	c.world.build_box(Transform3D(Basis(), Vector3(2.0, 8.0, -20.0)), Vector3(8.0, 6.0, 0.5), Mat.CONCRETE, true) # backstop
	await settle(c.world)

	var shooter := player(c, Vector3(0, 12.0, 0))
	shooter.active = false
	var landing := Landing.new()
	shooter.sprayer.relics.add_relic(landing)
	await step(2)
	shooter.look_at_point(shooter.camera.global_position + Vector3(0, 0, -20))
	await step(2)
	shooter.sprayer._rng.seed = 1 # same spread for every shot so the landings compare
	stock(shooter, Mat.WATER, 5)
	check(shooter.sprayer.spray_once(), "a shot into the calm air")
	check(await until(2.5, func() -> bool: return landing.hits > 0), "the calm shot lands")
	var calm_at := landing.at
	check(absf(calm_at.z - (-19.5)) < 1.5, "the calm shot reaches the backstop (z=%.1f)" % calm_at.z)

	weather.tonight = wind_front
	weather.heading = Vector3.RIGHT
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / float(clock.durations[RunClock.NIGHT]), true)
	check(weather.active() and weather.gust() == 1.0, "the wind front blows at full gust")
	var wall_p := player(c, Vector3(0, 6.1, 4.0))
	var open_p := player(c, Vector3(0, 6.1, -4.0))
	await step(3)
	await wait(0.5)
	var open_push: Vector3 = open_p.get("_blown")
	var lee_push: Vector3 = wall_p.get("_blown")
	check(not WindCone.sheltered(c, Vector3(0, 7.1, -4.0), Vector3.RIGHT), "a body in the open is not sheltered")
	check(WindCone.sheltered(c, Vector3(0, 7.1, 4.0), Vector3.RIGHT), "a body 2 m leeward of a 4 m wall is sheltered")
	check(open_push.length() > 1.0, "the wind front pushes a body in the open (%.2f)" % open_push.length())
	check(lee_push.length() <= open_push.length() * 0.05 * 1.01 + 0.001,
		"a sheltered body feels at most 0.05x the push (%.3f of %.2f)" % [lee_push.length(), open_push.length()])

	var hits_before := landing.hits
	shooter.sprayer._rng.seed = 1
	stock(shooter, Mat.WATER, 5)
	check(shooter.sprayer.spray_once(), "a shot across the wind front")
	check(await until(2.5, func() -> bool: return landing.hits > hits_before), "the windy shot lands")
	var downwind := (landing.at - calm_at).dot(weather.heading)
	check(downwind > 1.0, "a shot across the wind lands %.1f m downwind of where it lands in calm" % downwind)

	c.flood.level = 6.0 # the pad's top: the shot is near the waterline, at the 0.1x clamp
	await step(2)
	hits_before = landing.hits
	shooter.sprayer._rng.seed = 1
	stock(shooter, Mat.WATER, 5)
	check(shooter.sprayer.spray_once(), "a shot near the waterline")
	check(await until(2.5, func() -> bool: return landing.hits > hits_before), "the low shot lands")
	var low_downwind := (landing.at - calm_at).dot(weather.heading)
	check(absf(low_downwind - downwind * 0.1) < downwind * 0.03,
		"a shot near the waterline deflects at 0.1x full strength (%.2f against %.2f)" % [low_downwind, downwind])

	shooter.queue_free()
	wall_p.queue_free()
	open_p.queue_free()
	weather.queue_free()
	clock.queue_free()
