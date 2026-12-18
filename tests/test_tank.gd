# tests/run.sh tank
# The tank: one shared capacity, a mix of materials, weighted draw, overflow on store, per-material state decay.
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
	t.capacity = 20
	check(t.room() == 0 and t.fill(Mat.TIMBER, {}, 100) == 0 and t.total() == 25, "a full tank takes nothing")
	t.capacity = 40
	check(t.fill(Mat.TIMBER, {}, 100) == 15 and t.total() == 40 and t.room() == 0, "fill is limited by room")
	check(Tank.new().dominant() == -1, "nothing dominates an empty tank")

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

	print("store and decay")
	var s := Tank.new()
	check(s.store(Mat.FOAM, {}, 0.3).gained == 0, "a dig worth under a unit gains none yet")
	check(s.store(Mat.FOAM, {}, 0.3).gained == 1, "and the carry makes the next one a unit")
	s.capacity = 10
	var r := s.store(Mat.FOAM, {}, 10.4) # 20 units
	check(r.gained + r.lost == 20 and s.total() <= 10 and r.lost > 0, "what does not fit is lost (%s, total %d)" % [r, s.total()])
	var d := Tank.new()
	d.fill(Mat.TIMBER, {"temperature": 100.0, "fire_strength": 0.8}, 5)
	d.decay(Tank.DECAY_HALF_LIFE, {"temperature": 20.0})
	check(is_equal_approx(float(d.state_of(Mat.TIMBER).temperature), 60.0) and is_equal_approx(float(d.state_of(Mat.TIMBER).fire_strength), 0.4),
		"state halves toward ambient in 90 s (%s)" % d.state_of(Mat.TIMBER))
