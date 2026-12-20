# tests/run.sh tank
# The tank: one shared capacity, a mix of materials, proportional displacement when full, weighted draw, store carry.
extends TestLib


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1

	print("a mix")
	var t := Tank.new()
	check(t.empty() and t.total() == 0 and t.capacity == 300 and t.draw(rng) == {}, "starts empty, 300 units, nothing to draw")
	check(t.fill(Mat.FOAM, {"temperature": 100.0}, 10) == 10 and t.fill(Mat.CONCRETE, {}, 5) == 5, "fills two materials")
	check(t.total() == 15 and t.amount_of(Mat.FOAM) == 10 and t.amount_of(Mat.CONCRETE) == 5, "a mix, not a stack (%d)" % t.total())
	t.fill(Mat.FOAM, {"temperature": 20.0}, 10)
	check(is_equal_approx(float(t.state_of(Mat.FOAM).temperature), 60.0), "state blends weighted by amounts (%s)" % t.state_of(Mat.FOAM))
	check(t.dominant() == Mat.FOAM, "foam is the most of it")
	check(Tank.new().dominant() == -1, "nothing dominates an empty tank")

	print("displacement")
	var d := Tank.new()
	d.capacity = 100
	d.fill(Mat.CONCRETE, {}, 60)
	d.fill(Mat.STEEL, {}, 40)
	check(d.fill(Mat.WATER, {}, 20) == 20 and d.total() == 100 and d.amount_of(Mat.WATER) == 20
		and d.amount_of(Mat.CONCRETE) == 48 and d.amount_of(Mat.STEEL) == 32,
		"a full tank displaces in proportion")
	check(d.fill(Mat.FOAM, {}, 500) == 100 and d.total() == 100 and d.held.size() == 1,
		"a pulse bigger than the tank leaves only it")
	check(d.fill(Mat.FOAM, {"temperature": 100.0}, 10) == 10 and d.total() == 100 and d.amount_of(Mat.FOAM) == 100
		and is_equal_approx(float(d.state_of(Mat.FOAM).temperature), 28.0),
		"the same material tops itself up and blends state")
	check(d.held.values().all(func(e: Dictionary) -> bool: return int(e.amount) > 0), "no empty entries")

	var same := Tank.new()
	same.capacity = 100
	same.fill(Mat.CONCRETE, {}, 60)
	same.fill(Mat.FOAM, {"temperature": 20.0}, 40)
	check(same.fill(Mat.FOAM, {"temperature": 80.0}, 20) == 20 and same.total() == 100
		and same.amount_of(Mat.CONCRETE) == 40 and same.amount_of(Mat.FOAM) == 60,
		"same material displaces others first")

	var lr := Tank.new()
	lr.capacity = 100
	lr.fill(Mat.CONCRETE, {}, 34)
	lr.fill(Mat.STEEL, {}, 33)
	lr.fill(Mat.TIMBER, {}, 33)
	check(lr.fill(Mat.WATER, {}, 10) == 10 and lr.total() == 100 and lr.amount_of(Mat.CONCRETE) == 30
		and lr.amount_of(Mat.STEEL) == 30 and lr.amount_of(Mat.TIMBER) == 30 and lr.amount_of(Mat.WATER) == 10,
		"largest-remainder rounding keeps exact sum")
	check(lr.held.values().all(func(e: Dictionary) -> bool: return int(e.amount) > 0), "no empty entries after rounding")

	print("draw and pay")
	var big := Tank.new()
	big.capacity = 10000
	big.fill(Mat.FOAM, {}, 3000)
	big.fill(Mat.CONCRETE, {}, 1000)
	var foam := 0
	for i in 2000:
		if big.draw(rng).material == Mat.FOAM:
			foam += 1
	check(big.total() == 2000 and foam > 1400 and foam < 1600, "2000 draws take 2000 units, about three in four foam (%d)" % foam)
	var two := Tank.new()
	two.fill(Mat.FOAM, {}, 2)
	two.fill(Mat.CONCRETE, {}, 5)
	check(two.take_any(4, Mat.FOAM, rng) == 4 and two.amount_of(Mat.FOAM) == 0 and two.amount_of(Mat.CONCRETE) == 3, "pays from the first material, then the rest")
	check(two.take_any(10, Mat.FOAM, rng) == 3 and two.empty(), "pays what is left when there is less than asked")
	check(two.take(Mat.FOAM, 1) == 0, "taking what is not held takes nothing")

	print("store and no decay")
	var s := Tank.new()
	check(s.store(Mat.FOAM, {}, 0.3).gained == 0, "a dig worth under a unit gains none yet")
	check(s.store(Mat.FOAM, {}, 0.3).gained == 1, "and the carry makes the next one a unit")
	s.capacity = 10
	var r := s.store(Mat.CONCRETE, {}, 2.6) # 5 units into room of 9
	check(r.gained == 5 and r.displaced == 0 and s.total() == 6, "store with room displaces nothing (%s)" % r)
	var r2 := s.store(Mat.STEEL, {}, 5.2) # 10 units into room of 4 -> displaces 6
	check(r2.gained == 10 and r2.displaced == 6 and s.total() == 10 and s.amount_of(Mat.STEEL) == 10,
		"store past room displaces held (%s, total %d)" % [r2, s.total()])
	var r3 := s.store(Mat.FOAM, {}, 10.4) # 20 units into capacity 10
	check(r3.gained == 10 and r3.displaced == 10 and s.total() == 10 and s.amount_of(Mat.FOAM) == 10,
		"store bigger than capacity leaves only it (%s, total %d)" % [r3, s.total()])
	check(not s.has_method(&"decay") and not (Tank as Script).get_script_constant_map().has("DECAY_HALF_LIFE"),
		"no decay() or DECAY_HALF_LIFE")
