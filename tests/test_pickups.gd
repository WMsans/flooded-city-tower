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


## A script property on `obj`, or null when it does not exist yet.
func _member(obj: Object, pname: StringName) -> Variant:
	for p: Dictionary in obj.get_property_list():
		if StringName(p.name) == pname:
			return obj.get(pname)
	return null


func _live_pickups_at(city: CityWorld, at: Vector3, radius := 0.5) -> Array[Pickup]:
	var out: Array[Pickup] = []
	for node in city.pickups.get_children():
		if node is Pickup:
			var pp := node as Pickup
			if pp.is_inside_tree() and pp.global_position.distance_to(at) <= radius:
				out.append(pp)
	return out


func _visuals_at(city: CityWorld, at: Vector3, radius := 0.5) -> int:
	var n := 0
	var root: Variant = _member(city.pickups, &"_proxy_root")
	if root is Node3D:
		for child in (root as Node3D).get_children():
			if child is Node3D and (child as Node3D).global_position.distance_to(at) <= radius:
				n += 1
	return n + _live_pickups_at(city, at, radius).size()


## A pickup of `what` standing `off` from the middle of `p`'s body.
func _put(p: Player, what: StringName, value: Variant, off := Vector3(0, 0, -1)) -> Pickup:
	c.pickups._spawn({"what": what, "value": value, "at": p.global_position + Vector3.UP * Player.CHEST + off})
	return c.pickups.get_child(-1) as Pickup


func _run() -> void:
	print("the deal")
	var pickups_script: Script = load("res://game/world/pickups.gd")
	var quotas: Dictionary = pickups_script.get_script_constant_map().get(&"POI_QUOTAS", {})
	var expected_quotas := {&"island": 2, &"ruin_cluster": 2, &"ship": 3, &"wall": 3, &"floating_island": 3, &"spire": 4}
	check(quotas == expected_quotas and Pickups.GUARANTEED_COUNT == 4,
		"per-POI quotas and 4 guaranteed Intake match the spec (%s)" % [quotas])
	var g := CityTerrainGenerator.new()
	var bad: Array[String] = []
	var sizes: Array[int] = []
	for s in range(1, 21):
		g.seed = s
		var plan := Pickups.deal(g)
		sizes.append(plan.size())
		var starter_pts := g.get_spawn_points(&"starter_relic")
		if starter_pts.is_empty() or plan.is_empty() or plan[0].what != &"relic" or plan[0].value != &"bloody_burn" \
			or (plan[0].at as Vector3).distance_to(starter_pts[0]) > 0.001:
			bad.append("seed %d: entry 0 is not bloody_burn at starter_relic" % s)
		var ids := plan.map(func(e: Dictionary) -> StringName: return e.value)
		if not plan.all(func(e: Dictionary) -> bool: return e.what == &"relic" and Relics.ids().has(e.value)):
			bad.append("seed %d: an entry is not a known relic" % s)
		if ids.count(&"intake") < 4:
			bad.append("seed %d: %d intakes" % [s, ids.count(&"intake")])
		var low_intakes := plan.filter(func(e: Dictionary) -> bool: return e.value == &"intake" and (e.at as Vector3).y < 45.0).size()
		if low_intakes < 2:
			bad.append("seed %d: %d intakes below 45 m" % [s, low_intakes])
		var pois := g.get_pois()
		var anchor: Dictionary = {}
		var anchor_d := 1e9
		for poi: Dictionary in pois:
			var kind: StringName = poi.kind
			var ctr: Vector3 = poi.center
			var dist := Vector2(ctr.x, ctr.z).length()
			if kind == &"island" and dist < anchor_d:
				anchor_d = dist
				anchor = poi
			if kind == &"skyline":
				continue
			var need := int(quotas.get(kind, 0))
			var box := (poi.aabb as AABB).grow(2.5)
			var got := plan.filter(func(e: Dictionary) -> bool: return box.has_point(e.at)).size()
			if got < need:
				bad.append("seed %d %s: %d/%d relics" % [s, kind, got, need])
			if (kind == &"ship" or kind == &"island") and got == 0:
				bad.append("seed %d: empty %s" % [s, kind])
		if anchor.is_empty():
			bad.append("seed %d: no anchor island" % s)
		else:
			var anchor_box := (anchor.aabb as AABB).grow(2.5)
			var anchor_intakes := plan.filter(func(e: Dictionary) -> bool: return e.value == &"intake" and anchor_box.has_point(e.at)).size()
			if anchor_intakes < 1:
				bad.append("seed %d: no intake on anchor island" % s)
		var spots := {}
		for e in plan:
			if e.value == &"bloody_burn":
				continue
			spots[(e.at as Vector3).snapped(Vector3(2, 2, 2))] = spots.get((e.at as Vector3).snapped(Vector3(2, 2, 2)), 0) + 1
		if spots.values().any(func(n: int) -> bool: return n > 3):
			bad.append("seed %d: more than 3 on a spot" % s)
	check(bad.is_empty(), "seeds 1..20: starter Bloody Burn, per-POI quotas, 4 intakes (2 below 45 m, 1 anchor island) (%s)" % [bad.slice(0, 5)])
	check(sizes.min() >= 8, "every seed deals at least 8 relics (%s)" % [sizes])
	g.seed = 503
	var cut := Pickups.deal(g)
	check(cut.size() > Pickups.GUARANTEED_COUNT and cut.filter(func(e: Dictionary) -> bool: return e.value == &"intake").size() >= Pickups.GUARANTEED_COUNT,
		"guaranteed Intakes are dealt for seed 503")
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
			if e.value == &"intake" or e.value == &"bloody_burn":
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
	var base_plan := Pickups.deal(c.generator)
	var laid_ok := c.pickups.plan.size() == base_plan.size() and c.pickups.pending() == c.pickups.plan.size()
	if laid_ok:
		for i in base_plan.size():
			var e: Dictionary = c.pickups.plan[i]
			var b: Dictionary = base_plan[i]
			if e.what != b.what or e.value != b.value or int(e.get("idx", -1)) != i \
				or (e.at as Vector3).distance_to(b.at) > 0.001:
				laid_ok = false
				break
	check(laid_ok, "the city lays out its seed's pickups with plan indices")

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
	var pickup_script: Script = load("res://game/world/pickup.gd")
	var pick_consts: Dictionary = pickup_script.get_script_constant_map()
	check(pick_consts.get(&"WISP_RANGE") == 160.0 and pick_consts.get(&"WISP_HEIGHT") == 9.0
		and pick_consts.get(&"WISP_BOTTOM_RADIUS") == 0.24 and pick_consts.get(&"WISP_TOP_RADIUS") == 0.06,
		"Pickup exposes the 160 m wisp shape constants")
	var wisp := probe.find_child("Wisp", true, false) as MeshInstance3D
	var cyl := wisp.mesh as CylinderMesh if wisp != null else null
	var tier_col: Color = deep.color()
	check(cyl != null and is_equal_approx(cyl.bottom_radius, 0.24) and is_equal_approx(cyl.top_radius, 0.06)
		and is_equal_approx(cyl.height, 9.0), "a pickup is a tapered 0.24->0.06 x 9 m wisp")
	check(wisp != null and is_equal_approx(wisp.visibility_range_end, 160.0)
		and is_equal_approx(wisp.visibility_range_end_margin, 25.0)
		and wisp.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		and wisp.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"the wisp fades by 160 m and casts no shadow")
	var look := wisp.material_override as StandardMaterial3D if wisp != null else null
	check(look != null and look.emission_enabled and look.emission.is_equal_approx(tier_col),
		"the wisp glows in its relic colour")
	var core := probe.find_child("Core", true, false) as MeshInstance3D
	var core_mesh := core.mesh as SphereMesh if core != null else null
	check(core_mesh != null and core_mesh.radial_segments == 4 and core_mesh.rings == 2
		and is_equal_approx(core_mesh.radius, 0.24), "the core is a low-poly 0.24 m octahedron")
	var core_look := core.material_override as StandardMaterial3D if core != null else null
	check(core_look != null and core_look.emission_enabled and core_look.emission.is_equal_approx(tier_col),
		"the core glows in its relic colour")
	var ring := probe.find_child("PlinthRing", true, false) as MeshInstance3D
	var torus := ring.mesh as TorusMesh if ring != null else null
	check(torus != null and is_equal_approx(torus.inner_radius, 0.38) and is_equal_approx(torus.outer_radius, 0.55),
		"a dark plinth ring grounds the artifact")
	var burn := Relics.make(&"bloody_burn")
	check(burn != null and burn.color().is_equal_approx(BloodyBurnRelic.COLOR)
		and not BloodyBurnRelic.COLOR.is_equal_approx(Relics.TIER_COLOR[&"common"]),
		"bloody_burn has its own ember-crimson colour")
	var has_make := pickup_script.get_script_method_list().any(
		func(m: Dictionary) -> bool: return StringName(m.name) == &"make_visual")
	var burn_visual: Node3D = null
	if has_make:
		var made: Variant = pickup_script.call(&"make_visual", burn.color())
		if made is Node3D:
			burn_visual = made
	check(burn_visual != null, "Pickup.make_visual builds the shared visual")
	if burn_visual != null:
		var burn_wisp := burn_visual.find_child("Wisp", true, false) as MeshInstance3D
		var burn_look := burn_wisp.material_override as StandardMaterial3D if burn_wisp != null else null
		check(burn_look != null and burn_look.emission_enabled and burn_look.emission.is_equal_approx(BloodyBurnRelic.COLOR),
			"the shared visual glows in bloody_burn's ember-crimson")
		burn_visual.free()
	var burn_pickup := Pickup.new()
	burn_pickup.value = &"bloody_burn"
	_root.add_child(burn_pickup)
	var burn_live_wisp := burn_pickup.find_child("Wisp", true, false) as MeshInstance3D
	var burn_live_look := burn_live_wisp.material_override as StandardMaterial3D if burn_live_wisp != null else null
	check(burn_live_look != null and burn_live_look.emission_enabled
		and burn_live_look.emission.is_equal_approx(BloodyBurnRelic.COLOR),
		"a live bloody_burn pickup glows in its ember-crimson colour")
	burn_pickup.free()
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
		if n is Pickup:
			n.free()
	await step(1)

	print("visual proxies and 40 m handoff")
	p.active = false
	p.set_physics_process(false)
	p.remove_from_group(&"player")
	var pv := p.get_node_or_null(^"Viewer")
	if pv != null:
		pv.free()
	c.pickups.lay()
	var plan_count := c.pickups.plan.size()
	var proxy_dict: Dictionary = _member(c.pickups, &"_proxies") as Dictionary if _member(c.pickups, &"_proxies") is Dictionary else {}
	var proxy_root: Variant = _member(c.pickups, &"_proxy_root")
	check(proxy_dict.size() == plan_count and plan_count > 0, "lay creates one visual proxy per plan entry (%d)" % [proxy_dict.size()])
	var all_parented := proxy_root is Node3D and (proxy_root as Node3D).get_parent() == c.pickups
	if all_parented:
		for i in plan_count:
			var px: Variant = proxy_dict.get(i)
			if not (px is Node3D) or (px as Node3D).get_parent() != proxy_root \
				or (px as Node3D).position.distance_to(c.pickups.plan[i].at) > 0.001:
				all_parented = false
				break
	check(all_parented, "every proxy sits at its pending plan entry under Pickups")
	check(c.get_tree().get_nodes_in_group(&"pickup").is_empty(), "no live Pickup exists before a player is within 40 m")
	var far_idx := -1
	var far_len := 0.0
	for i in plan_count:
		var d := (c.pickups.plan[i].at as Vector3).length()
		if d > far_len:
			far_len = d
			far_idx = i
	check(far_idx >= 0 and far_len > 40.0, "the seed has a pending relic beyond 40 m (idx %d at %.1f m)" % [far_idx, far_len])
	c.pickups.lay()
	var proxies2: Variant = _member(c.pickups, &"_proxies")
	var proxy_dict2: Dictionary = proxies2 if proxies2 is Dictionary else {}
	var proxy_root2: Variant = _member(c.pickups, &"_proxy_root")
	check(proxy_root2 is Node3D and (proxy_root2 as Node3D).get_child_count() == c.pickups.plan.size()
		and proxy_dict2.size() == c.pickups.plan.size() and c.pickups.get_child_count() == 1,
		"calling lay again does not leak or duplicate proxies")
	var target_at: Vector3 = c.pickups.plan[far_idx].at
	var target_proxy: Variant = proxy_dict2.get(far_idx)
	var waiting_before := c.pickups.pending()
	p.add_to_group(&"player")
	p.global_position = target_at + Vector3.UP
	await wait(1.5)
	check(is_instance_valid(target_proxy) and _live_pickups_at(c, target_at).is_empty()
		and c.pickups.pending() == waiting_before, "the proxy waits and no live pickup spawns before the target ground loads")
	var viewer := VoxelViewer.new()
	viewer.view_distance = 64.0
	viewer.position = target_at
	_root.add_child(viewer)
	var spawned_ok := await until(120.0, func() -> bool: return not proxy_dict2.has(far_idx) and _live_pickups_at(c, target_at).size() == 1)
	check(spawned_ok, "the proxy is freed and exactly one live Pickup spawns at the target")
	var proxies_now: Dictionary = _member(c.pickups, &"_proxies") as Dictionary if _member(c.pickups, &"_proxies") is Dictionary else {}
	check(not is_instance_valid(target_proxy) and not proxies_now.has(far_idx)
		and _visuals_at(c, target_at) == 1,
		"zero proxy survives the 40 m handoff (no double visuals)")
	var live: Pickup = _live_pickups_at(c, target_at).front()
	live.take(p)
	await step(3)
	check(not is_instance_valid(live) and _live_pickups_at(c, target_at).is_empty()
		and _visuals_at(c, target_at) == 0,
		"taking the pickup leaves zero relic visuals at the spot")

	print("drowned proxy cleanup")
	var drown_idx := -1
	var drown_proxy: Variant = null
	var remaining_proxies: Dictionary = _member(c.pickups, &"_proxies") as Dictionary if _member(c.pickups, &"_proxies") is Dictionary else {}
	for k in remaining_proxies:
		if int(k) != far_idx:
			drown_idx = int(k)
			drown_proxy = remaining_proxies[k]
			break
	check(drown_idx >= 0 and drown_proxy is Node3D, "a pending proxy remains to test drowning")
	if drown_idx >= 0 and drown_proxy is Node3D:
		var drown_pos: Vector3 = (drown_proxy as Node3D).position
		c.flood.level = drown_pos.y + 3.0
		var drowned := await until(1.0, func() -> bool:
			var now: Variant = _member(c.pickups, &"_proxies")
			return now is Dictionary and not (now as Dictionary).has(drown_idx))
		check(drowned, "a proxy submerged above at.y + 2.0 is freed within 1 s")
		check(not is_instance_valid(drown_proxy) and not c.pickups._waiting.has(drown_idx),
			"the drowned proxy is gone and off the waiting list")
		c.flood.level = 0.0
