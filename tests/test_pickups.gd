# tests/run.sh pickups
# Relic pickups: where a seed deals them, what taking one does, and that they appear as their ground loads.
extends TestLib

class Cushion extends Relic:
	var bounces: Array[StringName] = []
	var ticks := 0
	var last_dt := 0.0
	func id() -> StringName: return &"t_cushion"
	func tier() -> StringName: return &"uncommon"
	func on_land(_material: int, _speed: float, _built: bool) -> float: return 0.5
	func on_bounce(source: StringName) -> void: bounces.append(source)
	func on_air_tick(dt: float) -> void:
		ticks += 1
		last_dt = dt


class TierFixture extends Relic:
	var key: StringName = &"t_common"
	var which: StringName = &"common"
	func id() -> StringName: return key
	func tier() -> StringName: return which


class UncommonFixture extends TierFixture:
	func _init() -> void:
		key = &"t_uncommon"
		which = &"uncommon"


class RareFixture extends TierFixture:
	func _init() -> void:
		key = &"t_rare"
		which = &"rare"


class ChaoticFixture extends TierFixture:
	func _init() -> void:
		key = &"t_chaotic"
		which = &"chaotic"


var c: CityWorld


## A pickup of `what` standing `off` from the middle of `p`'s body.
func _put(p: Player, what: StringName, value: Variant, off := Vector3(0, 0, -1)) -> Pickup:
	c.pickups._spawn({"what": what, "value": value, "at": p.global_position + Vector3.UP * Player.CHEST + off})
	return c.pickups.get_child(-1) as Pickup


func _run() -> void:
	print("the deal")
	var g := CityTerrainGenerator.new()
	var bad: Array[String] = []
	var sizes: Array[int] = []
	for s in range(1, 21):
		g.seed = s
		var plan := Pickups.deal(g)
		sizes.append(plan.size())
		var ids := plan.map(func(e: Dictionary) -> StringName: return e.value)
		if not plan.all(func(e: Dictionary) -> bool: return e.what == &"relic" and Relics.ids().has(e.value)):
			bad.append("seed %d: an entry is not a known relic" % s)
		if ids.count(&"intake") < 4:
			bad.append("seed %d: %d intakes" % [s, ids.count(&"intake")])
		var low_intakes := plan.filter(func(e: Dictionary) -> bool: return e.value == &"intake" and (e.at as Vector3).y < 45.0).size()
		if low_intakes < 2:
			bad.append("seed %d: %d intakes below 45 m" % [s, low_intakes])
		if plan.size() != Pickups.SOLO_TOTAL:
			bad.append("seed %d: %d relics" % [s, plan.size()])
		var spots := {}
		for e in plan:
			spots[(e.at as Vector3).snapped(Vector3(2, 2, 2))] = spots.get((e.at as Vector3).snapped(Vector3(2, 2, 2)), 0) + 1
		if spots.values().any(func(n: int) -> bool: return n > 3):
			bad.append("seed %d: more than 3 on a spot" % s)
	check(Pickups.SOLO_TOTAL == 32 and Pickups.GUARANTEED_COUNT == 4, "solo deals 32 relics with 4 guaranteed Intake")
	check(bad.is_empty(), "seeds 1..20: known relics, 32 each, 4 intakes (2 below 45 m), at most 3 a spot (%s)" % [bad])
	check(sizes.min() >= 8, "every seed deals at least 8 relics (%s)" % [sizes])
	g.seed = 503
	var cut := Pickups.deal(g)
	check(cut.size() == Pickups.SOLO_TOTAL and cut.filter(func(e: Dictionary) -> bool: return e.value == &"intake").size() >= Pickups.GUARANTEED_COUNT,
		"guaranteed Intakes are chosen inside the dealt 32 (seed 503)")
	g.seed = 1139
	var cut_low := Pickups.deal(g).filter(func(e: Dictionary) -> bool: return e.value == &"intake" and (e.at as Vector3).y < 45.0).size()
	check(cut_low >= 2, "at least 2 dealt Intakes stay below 45 m (seed 1139 has %d)" % cut_low)
	var saved := Relics._by_id.duplicate()
	Relics.make(&"")
	Relics._by_id[&"t_common"] = TierFixture.new().get_script()
	Relics._by_id[&"t_uncommon"] = UncommonFixture.new().get_script()
	Relics._by_id[&"t_rare"] = RareFixture.new().get_script()
	Relics._by_id[&"t_chaotic"] = ChaoticFixture.new().get_script()
	var mixed: Array[String] = []
	for s in [1, 2, 3]:
		g.seed = s
		var plan := Pickups.deal(g)
		var spot_tiers := {}
		for e in plan:
			if e.value == &"intake":
				continue
			var at: Vector3 = e.at
			var spot := Vector3.ZERO
			var best := 1e9
			for tier: StringName in Pickups.PER_SPOT:
				for p_at: Vector3 in g.get_spawn_points(tier):
					var d := at.distance_squared_to(p_at)
					if d < best:
						best = d
						spot = p_at
			var t := Relics.make(e.value).tier()
			if spot_tiers.has(spot) and spot_tiers[spot] != t:
				mixed.append("seed %d %s: %s vs %s" % [s, spot, spot_tiers[spot], t])
			else:
				spot_tiers[spot] = t
	Relics._by_id = saved
	check(mixed.is_empty(), "every relic on a spot shares the spot's rolled tier (%s)" % [mixed.slice(0, 3)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var chaotic := 0
	for i in 2000:
		if Pickups.roll_tier(&"crate_high", rng) == &"chaotic":
			chaotic += 1
	var share := float(chaotic) / 2000.0
	check(share >= 0.12 and share <= 0.18, "crate_high rolls chaotic 12..18%% of the time (%.3f)" % share)
	check(Pickups.TIER_WEIGHTS[&"crate_low"] == [72, 20, 5, 3] and Pickups.TIER_WEIGHTS[&"crate_mid"] == [50, 30, 14, 6]
		and Pickups.TIER_WEIGHTS[&"crate_high"] == [25, 30, 30, 15], "tier weights match the spec")
	g.seed = 7
	check(Pickups.deal(g) == Pickups.deal(g), "one seed, one deal")
	var other := CityTerrainGenerator.new()
	other.seed = 8
	check(Pickups.deal(g) != Pickups.deal(other), "another seed, another deal")

	c = await city()
	check(c.pickups.plan == Pickups.deal(c.generator) and c.pickups.pending() == c.pickups.plan.size(),
		"the city lays out its seed's pickups")

	print("taking")
	var p := player(c, Vector3(0, 2.1, 2))
	await step(3)
	var tank := _put(p, &"relic", &"deep_tank")
	tank.take(p)
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 1 and tank.is_queued_for_deletion(), "a relic pickup gives the relic, and goes")
	_put(p, &"relic", &"deep_tank").take(p)
	check(p.sprayer.relics.stacks_of(&"deep_tank") == 2 and p.sprayer.relics.items.size() == 1, "the same relic again is a second stack, not a second relic")
	p.sprayer.relics.reset()
	check(p.sprayer.relics.items.is_empty(), "a restart leaves none")

	print("interact")
	await step(2)
	var far := _put(p, &"relic", &"jet", Vector3(0, 0, -2.5))
	p.interact()
	check(not far.is_queued_for_deletion() and p.sprayer.relics.stacks_of(&"jet") == 0, "nothing beyond 2 m is taken")
	var near := _put(p, &"relic", &"wide_coat", Vector3(0, 0, 1))
	var farther := _put(p, &"relic", &"jet", Vector3(0, 0, -1.6))
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	p._handle_sprayer_input(e)
	check(near.is_queued_for_deletion() and p.sprayer.relics.stacks_of(&"wide_coat") == 1 and not farther.is_queued_for_deletion(),
		"interact takes the nearest within 2 m, one at a time")

	print("player hooks")
	var cushion := Cushion.new()
	p.sprayer.relics.add_relic(cushion)
	check(p.land_scale.is_valid() and is_equal_approx(float(p.land_scale.call(Mat.FOAM, 10.0, false)), 0.5),
		"player land_scale asks the relic set")
	p.bounced.emit(&"rubber")
	check(cushion.bounces == [&"rubber"], "player bounced reaches on_bounce")
	p.global_position += Vector3.UP * 2.0
	await step(3)
	check(cushion.ticks > 0 and cushion.last_dt > 0.0, "airborne frames reach on_air_tick (%d)" % cushion.ticks)
	p.global_position = Vector3(0, 2.1, 2)
	p.velocity = Vector3.ZERO
	await step(1)

	print("wisps and look-at label")
	p.camera.current = true
	var probe := _put(p, &"relic", &"deep_tank", Vector3(0, -Player.CHEST, -4))
	await step(2)
	var deep := Relics.make(&"deep_tank")
	var wisp: MeshInstance3D = null
	for m: MeshInstance3D in probe.find_children("*", "MeshInstance3D", true, false):
		wisp = m
		break
	var cyl := wisp.mesh as CylinderMesh if wisp != null else null
	var tier_col: Color = Relics.TIER_COLOR[deep.tier()]
	check(cyl != null and is_equal_approx(cyl.top_radius, 0.08) and is_equal_approx(cyl.bottom_radius, 0.08)
		and is_equal_approx(cyl.height, 6.0), "a pickup is a tall thin 0.08 x 6 m wisp")
	check(wisp != null and is_equal_approx(wisp.visibility_range_end, 90.0), "the wisp is visible to 90 m")
	var look := wisp.material_override as StandardMaterial3D if wisp != null else null
	check(look != null and look.emission_enabled and look.emission.is_equal_approx(tier_col) and look.albedo_color.is_equal_approx(tier_col),
		"the wisp glows in its tier colour")
	var labels := probe.find_children("*", "Label3D", true, false)
	var label := labels[0] as Label3D if not labels.is_empty() else null
	check(label != null and label.text.contains(deep.title()) and label.text.contains(deep.blurb()),
		"the pickup label shows title and blurb")
	check(label != null and label.modulate.is_equal_approx(tier_col), "the label title is in the tier colour")
	p.look_at_point(Vector3(probe.global_position.x, p.camera.global_position.y, probe.global_position.z))
	await step(2)
	check(label != null and label.visible, "the label shows 4 m away looking horizontally at the wisp")
	check(label != null and not label.text.contains("[E]"), "no [E] prompt beyond 2.5 m")
	p.look_at_point(probe.global_position + Vector3(0, 4, 0))
	await step(2)
	check(label != null and not label.visible, "the label hides when not aimed at it")
	probe.global_position = p.global_position + Vector3(0, 0, -2)
	p.look_at_point(Vector3(probe.global_position.x, p.camera.global_position.y, probe.global_position.z))
	await step(2)
	check(label != null and label.visible and label.text.contains("[E]"), "the label appends [E] within 2.5 m")
	probe.global_position = p.global_position + Vector3(0, 0, -10)
	p.look_at_point(Vector3(probe.global_position.x, p.camera.global_position.y, probe.global_position.z))
	await step(2)
	check(label != null and not label.visible, "the label is hidden at 10 m")
	for n in c.pickups.get_children():
		n.free()

	print("pickups appear as their ground loads")
	var at := Vector3.ZERO
	for entry in c.pickups.plan:
		if (entry.at as Vector3).length() > at.length():
			at = entry.at
	var waiting := c.pickups.pending()
	p.active = false
	p.set_physics_process(false)
	p.get_node(^"Viewer").free()
	p.global_position = at + Vector3.UP
	await wait(1.5)
	check(c.pickups.get_child_count() == 0 and c.pickups.pending() == waiting, "none before the ground is there")
	var viewer := VoxelViewer.new()
	viewer.view_distance = 64.0
	viewer.position = at
	_root.add_child(viewer)
	check(await until(120.0, func() -> bool: return c.pickups.get_child_count() > 0), "one appears at %s" % [at])
	check(c.pickups.pending() < waiting and c.world.is_area_ready(AABB(at - Vector3(2, 2, 2), Vector3(4, 4, 4)), true),
		"off the waiting list, on ground with collision")
