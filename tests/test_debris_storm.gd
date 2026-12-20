# tests/run.sh debris_storm
# Storm Debris: telegraphed pieces that smash flimsy roofs, crack and break masonry over hits, leave steel whole,
# and hurt exposed players at altitude but not under a roof.
extends TestLib

var c: CityWorld
var clock: RunClock
var w: Weather
var d: StormDebris
var _impacts := 0


func _run() -> void:
	c = await city()
	clock = RunClock.new()
	clock.flood = c.flood
	clock.night = 2
	_root.add_child(clock)
	w = Weather.new()
	w.city = c
	w.clock = clock
	_root.add_child(w)
	await step(2)
	await _wiring()
	await _roofs()
	await _players()
	await _spawning()
	print("cleanup")
	var child := d
	w.free()
	await step(2)
	check(not is_instance_valid(child) and not is_instance_valid(w), "freeing weather frees the debris system")
	var fresh_c := Vector3(6, 20, -8)
	_block(fresh_c, Mat.CONCRETE)
	await settle(c.world)
	var fresh := Weather.new()
	fresh.city = c
	fresh.clock = clock
	_root.add_child(fresh)
	var next: Array[StringName] = [&"debris"]
	fresh.tonight = next
	await step(1)
	var fresh_debris := fresh.get_node_or_null(^"StormDebris") as StormDebris
	var landed := [false]
	if fresh_debris:
		fresh_debris.impacted.connect(func(_at: Vector3) -> void: landed[0] = true)
		fresh_debris.drop(_top(fresh_c))
	var ok := await until(4.0, func() -> bool: return landed[0])
	check(ok and not _empty_above(fresh_c) and _surface_material(fresh_c) == Mat.CONCRETE,
		"a fresh weather starts with no debris hit state")
	fresh.free()


func _wiring() -> void:
	print("wiring and constants")
	check(is_equal_approx(StormDebris.TELEGRAPH, 1.2) and is_equal_approx(StormDebris.HIT, 30.0)
		and is_equal_approx(StormDebris.PER_SQUALL_SECOND, 1.5) and is_equal_approx(StormDebris.PER_LULL_SECOND, 0.1)
		and is_equal_approx(StormDebris.SPREAD, 20.0),
		"telegraph 1.2 s, hit 30, 1.5 pieces/s in squalls and 0.1 in lulls, 20 m spread")
	var debris_fronts: Array[StringName] = [&"debris"]
	w.tonight = debris_fronts
	await step(1)
	d = w.get_node_or_null(^"StormDebris") as StormDebris
	check(d != null, "weather adds StormDebris as a child when debris is tonight")
	var rain_fronts: Array[StringName] = [&"rain"]
	w.tonight = rain_fronts
	await step(1)
	check(w.get_node_or_null(^"StormDebris") == null, "and removes it when debris is not tonight")
	w.tonight = debris_fronts
	await step(1)
	d = w.get_node_or_null(^"StormDebris") as StormDebris
	check(d != null, "and adds a fresh one again")
	if d:
		d.impacted.connect(func(_at: Vector3) -> void: _impacts += 1)


## The surface point on the roof built with its middle at `center`.
func _top(center: Vector3) -> Vector3:
	var hit := c.world.raycast(center + Vector3.UP * 2.0, Vector3.DOWN, 4.0)
	return hit.position if not hit.is_empty() else center + Vector3.UP * 0.5


func _drop_and_wait(at: Vector3) -> bool:
	var before := _impacts
	d.drop(at)
	return await until(4.0, func() -> bool: return _impacts > before)


func _block(center: Vector3, material: int) -> void:
	c.world.build_box(Transform3D(Basis(), center), Vector3(2, 0.5, 2), material, true)


func _empty_above(center: Vector3) -> bool:
	return c.world.raycast(center + Vector3.UP * 4.0, Vector3.DOWN, 6.0).is_empty()


func _surface_material(center: Vector3) -> int:
	var hit := c.world.raycast(center + Vector3.UP * 4.0, Vector3.DOWN, 6.0)
	return int(hit.get("material", -1))


func _roofs() -> void:
	print("roofs")
	var foam_c := Vector3(-6, 20, 0)
	var conc1_c := Vector3(0, 20, 0)
	var conc2_c := Vector3(6, 20, 0)
	var conc3_c := Vector3(-6, 20, -8)
	var steel_c := Vector3(0, 20, -8)
	for spec in [[foam_c, Mat.FOAM], [conc1_c, Mat.CONCRETE], [conc2_c, Mat.CONCRETE],
			[conc3_c, Mat.CONCRETE], [steel_c, Mat.STEEL]]:
		_block(spec[0], spec[1])
	await settle(c.world)

	# foam: one hit makes a hole
	var at_foam := _top(foam_c)
	var before := _impacts
	d.drop(at_foam)
	await wait(0.6)
	check(_impacts == before and d.get_node_or_null(^"DebrisShadow") != null,
		"a dark shadow marks the landing spot during the 1.2 s telegraph")
	check(await until(3.0, func() -> bool: return _impacts > before), "the piece falls and lands after the telegraph")
	check(d.get_node_or_null(^"DebrisShadow") == null, "the shadow is gone on impact")
	check(_empty_above(foam_c), "a foam roof is smashed straight through on one hit")

	# concrete: 1 intact, 2 broken concrete, 3 hole
	var at1 := _top(conc1_c)
	check(await _drop_and_wait(at1), "one piece lands on the first concrete roof")
	check(not _empty_above(conc1_c) and _surface_material(conc1_c) == Mat.CONCRETE,
		"a concrete roof is intact after 1 hit")
	var at2 := _top(conc2_c)
	check(await _drop_and_wait(at2), "one piece lands on the second concrete roof")
	check(await _drop_and_wait(at2), "and a second piece lands there too")
	check(_surface_material(conc2_c) == Mat.BROKEN_CONCRETE, "after 2 hits concrete is broken concrete")
	var at3 := _top(conc3_c)
	for i in 3:
		check(await _drop_and_wait(at3), "hit %d lands on the third concrete roof" % (i + 1))
	check(_empty_above(conc3_c), "a concrete roof is a hole after 3 hits")

	# steel: untouched after five hits
	var at_steel := _top(steel_c)
	for i in 5:
		check(await _drop_and_wait(at_steel), "hit %d lands on the steel roof" % (i + 1))
	check(not _empty_above(steel_c) and _surface_material(steel_c) == Mat.STEEL,
		"steel stays intact after 5 hits")


func _players() -> void:
	print("players")
	var p := player(c, Vector3(0, 2.1, 0))
	await step(5)
	p.active = false
	p.velocity = Vector3.ZERO
	p.health = 100.0
	c.flood.level = p.global_position.y - 80.0
	var ground := c.world.raycast(Vector3(0.6, 6, 0), Vector3.DOWN, 6.0)
	check(not ground.is_empty(), "there is ground beside the player")
	if not ground.is_empty():
		check(await _drop_and_wait(ground.position), "a piece lands in the open beside the player at +80 m")
	check(absf(p.health - 70.0) <= 1.0, "an exposed player at +80 m takes 30 HP (health %.1f)" % p.health)
	check(p.velocity.length() >= 7.9, "and is knocked back at 8 m/s (%.1f)" % p.velocity.length())

	p.health = 100.0
	p.velocity = Vector3.ZERO
	var roof_c := Vector3(0, 4.5, 0)
	_block(roof_c, Mat.CONCRETE) # bottom y = 4.0, just over the player's 3.9 head
	await settle(c.world)
	var roof_top := _top(roof_c)
	check(await _drop_and_wait(roof_top), "a piece lands on the concrete roof over the player")
	check(is_equal_approx(p.health, 100.0), "a roof protects the player under it (health %.1f)" % p.health)
	p.queue_free()
	await step(2)


func _pieces_alive() -> int:
	var n := 0
	for child in d.get_children():
		if child.name == &"DebrisShadow" or child.name == &"DebrisPiece":
			n += 1
	return n


func _spawning() -> void:
	print("spawning")
	var p := player(c, Vector3(0, 2.1, 0))
	await step(5)
	p.active = false
	var dur := float(clock.durations[RunClock.NIGHT])
	clock.set_phase_progress(RunClock.NIGHT, 20.0 / dur, true) # inside the first squall
	await step(1)
	check(w.squall() == &"squall", "20 s into the night is a squall")
	check(await until(2.0, func() -> bool: return _pieces_alive() > 0), "a squall spawns telegraphed pieces round the player")
	clock.set_phase_progress(RunClock.DAY, 0.0, true)
	await step(2)
	await until(4.0, func() -> bool: return _pieces_alive() == 0)
	clock.set_phase_progress(RunClock.NIGHT, 0.0, true) # the first lull
	await step(1)
	check(w.squall() == &"lull", "nightfall starts in a lull")
	await wait(1.0)
	check(_pieces_alive() == 0, "a lull spawns at 0.1/s: no piece in the first second")
	p.queue_free()
	await step(2)
