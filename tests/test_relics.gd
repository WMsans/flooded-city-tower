# tests/run.sh relics
# The relic framework: stacks, the stat fold in pickup order, hook dispatch, relics that keep their own state.
extends TestLib


class Doubler extends Relic:
	func id() -> StringName: return &"t_double"
	func modify(stat: StringName, v: float) -> float:
		return v * pow(2.0, stacks) if stat == Stats.TANK_CAPACITY else v


## The creator's example: spraying raises the siphon radius by 0.1% a shot.
class Creeper extends Relic:
	var hits := 0
	func id() -> StringName: return &"t_creep"
	func on_shot(_shot: Shot) -> void: hits += 1
	func modify(stat: StringName, v: float) -> float:
		return v * (1.0 + 0.001 * hits) if stat == Stats.DIG_RADIUS else v


class PlusOne extends Relic:
	func id() -> StringName: return &"t_plus"
	func modify(stat: StringName, v: float) -> float: return v + 1.0 if stat == Stats.DIG_RADIUS else v


class TimesTwo extends Relic:
	func id() -> StringName: return &"t_times"
	func modify(stat: StringName, v: float) -> float: return v * 2.0 if stat == Stats.DIG_RADIUS else v


class ToVeneer extends Relic:
	func id() -> StringName: return &"t_veneer"
	func on_shot(shot: Shot) -> void: shot.veneer = true


class ToMortar extends Relic:
	func id() -> StringName: return &"t_mortar"
	func on_shot(shot: Shot) -> void: shot.trajectory = &"mortar"


class TieredLand extends Relic:
	var key: StringName = &"t_land"
	var mult := 0.5
	func id() -> StringName: return key
	func tier() -> StringName: return &"rare"
	func on_land(_material: int, _impact_speed: float, _built: bool) -> float: return mult


class HookRelic extends Relic:
	var bounces: Array[StringName] = []
	var ticks := 0
	func id() -> StringName: return &"t_hooks"
	func on_bounce(source: StringName) -> void: bounces.append(source)
	func on_air_tick(_dt: float) -> void: ticks += 1


func _run() -> void:
	print("stacks and stats")
	var set := RelicSet.new()
	var changes := [0]
	set.changed.connect(func() -> void: changes[0] += 1)
	set.add_relic(Doubler.new())
	set.add_relic(Doubler.new())
	check(set.items.size() == 1 and set.stacks_of(&"t_double") == 2, "the same relic twice is one relic with 2 stacks")
	check(set.modify(Stats.TANK_CAPACITY, 300.0) == 1200.0 and set.modify(Stats.REACH, 4.0) == 4.0, "a stat folds in, another stat is left alone")
	check(changes[0] == 2, "changed fires on each pickup (%d)" % changes[0])
	var many := RelicSet.new()
	for i in 40:
		many.add_relic(Doubler.new())
	check(int(many.modify(Stats.TANK_CAPACITY, 300.0)) == 300 * (1 << 40), "40 stacks of x2 stay an exact integer (%d)" % int(many.modify(Stats.TANK_CAPACITY, 300.0)))
	check(set.stacks_of(&"nope") == 0, "a relic never taken has no stacks")

	print("order")
	var ab := RelicSet.new()
	ab.add_relic(PlusOne.new())
	ab.add_relic(TimesTwo.new())
	var ba := RelicSet.new()
	ba.add_relic(TimesTwo.new())
	ba.add_relic(PlusOne.new())
	check(ab.modify(Stats.DIG_RADIUS, 1.0) == 4.0 and ba.modify(Stats.DIG_RADIUS, 1.0) == 3.0, "the fold runs in pickup order")

	print("hooks and state")
	var live := RelicSet.new()
	live.add_relic(Creeper.new())
	for i in 10:
		live.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	check(is_equal_approx(live.modify(Stats.DIG_RADIUS, 1.0), 1.01), "a relic keeps its own state: 10 shots, +1%% (%f)" % live.modify(Stats.DIG_RADIUS, 1.0))
	var both := RelicSet.new()
	both.add_relic(ToVeneer.new())
	both.add_relic(ToMortar.new())
	var shot := Shot.stream(Mat.FOAM, {})
	both.emit(&"on_shot", [shot])
	check(shot.veneer and shot.trajectory == &"mortar", "orthogonal shot flags compose (%s, veneer=%s)" % [shot.trajectory, shot.veneer])
	var base := Shot.stream(Mat.FOAM, {})
	check(base.trajectory == &"stream" and not base.veneer and base.veneer_scale == 3.0 and base.ribbon_len == 0.0
		and base.pellets == 1 and base.bounces == 0 and base.echoes == 0 and Shot.MAX_PROJECTILES == 18
		and base.radius == 0.5 and base.cost == 1 and base.speed == 26.0 and base.gravity == 14.0
		and base.cooldown == 0.08 and base.recoil == 0.6, "the base shot is the Stream")
	live.reset()
	check(live.items.is_empty() and live.modify(Stats.DIG_RADIUS, 1.0) == 1.0, "reset leaves no relics")
	check(Relics.make(&"nope") == null, "an unknown id makes nothing")

	print("tiers and traversal hooks")
	var plain := Relic.new()
	check(plain.tier() == &"common" and plain.color() == Relics.TIER_COLOR[&"common"], "a relic is common and tier-coloured by default")
	var rare := TieredLand.new()
	check(rare.tier() == &"rare" and rare.color() == Relics.TIER_COLOR[&"rare"], "a tiered relic takes its tier's colour")
	check(Relics.TIER_COLOR[&"common"] == Color.WHITE and Relics.TIER_COLOR[&"uncommon"].is_equal_approx(Color(0.2, 0.85, 0.4))
		and Relics.TIER_COLOR[&"rare"].is_equal_approx(Color(1.0, 0.8, 0.2))
		and Relics.TIER_COLOR[&"chaotic"].is_equal_approx(Color(0.7, 0.2, 0.8)), "the four tier colours match the spec")
	check(is_equal_approx(plain.on_land(Mat.CONCRETE, 10.0, false), 1.0), "on_land defaults to no fall-damage change")
	var empty_set := RelicSet.new()
	check(empty_set.land_scale(Mat.CONCRETE, 10.0, false) == 1.0, "land_scale with no relics is 1.0")
	var landing := RelicSet.new()
	var half := TieredLand.new()
	var three_quarters := TieredLand.new()
	three_quarters.key = &"t_land2"
	three_quarters.mult = 0.75
	landing.add_relic(half)
	landing.add_relic(three_quarters)
	check(is_equal_approx(landing.land_scale(Mat.CONCRETE, 12.0, true), 0.375), "land_scale is the product of every relic's on_land (%f)" % landing.land_scale(Mat.CONCRETE, 12.0, true))
	var hooked := RelicSet.new()
	var watch := HookRelic.new()
	hooked.add_relic(watch)
	hooked.emit(&"on_bounce", [&"rubber"])
	hooked.emit(&"on_air_tick", [0.016])
	check(watch.bounces == [&"rubber"] and watch.ticks == 1, "bounce and air-tick hooks dispatch with their arguments")

	print("the relic pool")
	check(Relics.ids().size() == 15, "fifteen relics in the catalog so far (%d)" % Relics.ids().size())
	for id in Relics.ids():
		var r := Relics.make(id)
		check(r.id() == id and r.title() != "" and r.blurb() != "" and r.tier() != &"" and Relics.TIER_COLOR.has(r.tier())
			and r.weight() >= 0.0, "%s has a tier, title and blurb" % id)
	check(is_equal_approx(Relics.make(&"intake").weight(), 0.5) and Relics.make(&"deep_tank").weight() == 1.0, "intake is half as likely in random rolls as other relics")
	for row: Array in [[&"deep_tank", Stats.TANK_CAPACITY, 300.0, 600.0], [&"wide_bore", Stats.DIG_RADIUS, 1.0, 1.2],
			[&"quick_pull", Stats.DIG_RATE, 6.0, 7.5], [&"heavy_shot", Stats.SHOT_RADIUS, 0.5, 0.59],
			[&"fast_trigger", Stats.FIRE_RATE, 1.0, 1.25], [&"backdraft", Stats.RECOIL, 0.6, 0.81],
			[&"intake", Stats.CARVE_HARDNESS, 1.0, 2.0], [&"long_reach", Stats.REACH, 4.0, 5.0]]:
		var one := RelicSet.new()
		one.add(row[0])
		check(is_equal_approx(one.modify(row[1], row[2]), row[3]), "%s: %s %s -> %s (%s)" % [row[0], row[1], row[2], row[3], one.modify(row[1], row[2])])
	var four := RelicSet.new()
	for i in 4:
		four.add(&"intake")
	check(four.modify(Stats.CARVE_HARDNESS, 1.0) == 5.0, "four intakes reach hardness 5")
	var coat := RelicSet.new()
	coat.add(&"wide_coat")
	var vshot := Shot.stream(Mat.FOAM, {})
	coat.emit(&"on_shot", [vshot])
	check(vshot.veneer and is_equal_approx(vshot.veneer_scale, 3.0) and vshot.trajectory == &"stream", "wide coat sets veneer 3.0")
	coat.add(&"wide_coat")
	var vshot2 := Shot.stream(Mat.FOAM, {})
	coat.emit(&"on_shot", [vshot2])
	check(is_equal_approx(vshot2.veneer_scale, 3.8), "two wide coats set veneer_scale 3.8")
	coat.add(&"mortar")
	var mshot := Shot.stream(Mat.FOAM, {})
	coat.emit(&"on_shot", [mshot])
	check(mshot.trajectory == &"mortar" and mshot.veneer and mshot.cost == 4 and is_equal_approx(mshot.radius, 1.0)
		and is_equal_approx(mshot.speed, 14.0) and is_equal_approx(mshot.gravity, 18.0)
		and is_equal_approx(mshot.cooldown, 0.55) and is_equal_approx(mshot.recoil, 1.2),
		"mortar composes with wide coat")
	coat.add(&"jet")
	var cshot := Shot.stream(Mat.FOAM, {})
	coat.emit(&"on_shot", [cshot])
	check(cshot.trajectory == &"cannonball" and cshot.veneer and is_equal_approx(cshot.radius, 1.0)
		and is_equal_approx(cshot.speed, 30.0) and is_equal_approx(cshot.gravity, 6.0)
		and is_equal_approx(cshot.recoil, 2.4), "mortar + jet resolves to cannonball")
	var jet_first := RelicSet.new()
	jet_first.add(&"jet")
	var jshot := Shot.stream(Mat.FOAM, {})
	jet_first.emit(&"on_shot", [jshot])
	check(jshot.trajectory == &"jet" and is_equal_approx(jshot.speed, 46.8) and is_equal_approx(jshot.gravity, 3.5)
		and is_equal_approx(jshot.cooldown, 0.08 / 1.8) and is_equal_approx(jshot.recoil, 1.5), "jet scales speed, gravity, fire rate, recoil")
	jet_first.add(&"mortar")
	var cshot2 := Shot.stream(Mat.FOAM, {})
	jet_first.emit(&"on_shot", [cshot2])
	check(cshot2.trajectory == &"cannonball" and is_equal_approx(cshot2.radius, 1.0)
		and is_equal_approx(cshot2.speed, 30.0) and is_equal_approx(cshot2.gravity, 6.0)
		and is_equal_approx(cshot2.recoil, 2.4), "jet + mortar also resolves to cannonball")


	print("common tier effects")
	var common_meta := {
		&"intake": ["Intake", "Carve harder materials (+1 tier)."],
		&"deep_tank": ["Deep Tank", "Doubles tank capacity."],
		&"wide_bore": ["Wide Bore", "Carves wider siphon craters."],
		&"quick_pull": ["Quick Pull", "Faster siphon pulse rate."],
		&"long_reach": ["Long Reach", "Siphon and spray from further away."],
		&"heavy_shot": ["Heavy Shot", "Sprays larger building mass."],
		&"fast_trigger": ["Fast Trigger", "Faster spray cadence."],
		&"backdraft": ["Backdraft", "Stronger spray recoil thrust."],
		&"featherweight": ["Featherweight", "Chance for shots to cost zero tank."],
		&"salvo_pump": ["Salvo Pump", "Every Nth siphon pulse yields double."],
		&"footing_spray": ["Footing Spray", "Spraying nearby refills climbing grip."],
		&"soft_touch": ["Soft Touch", "Your own sprayed builds cushion falls."],
	}
	for id: StringName in common_meta:
		var r := Relics.make(id)
		check(r != null and r.tier() == &"common" and r.color() == Relics.TIER_COLOR[&"common"]
			and r.title() == common_meta[id][0] and r.blurb() == common_meta[id][1],
			"%s: common tier, white, title and blurb verbatim" % id)
	var intake2 := RelicSet.new()
	intake2.add(&"intake")
	intake2.add(&"intake")
	check(intake2.modify(Stats.CARVE_HARDNESS, 1.0) == 3.0, "intake 2: hardness 3 (%s)" % intake2.modify(Stats.CARVE_HARDNESS, 1.0))
	var intake6 := RelicSet.new()
	for i in 6:
		intake6.add(&"intake")
	check(intake6.modify(Stats.CARVE_HARDNESS, 1.0) == 5.0 and is_equal_approx(intake6.modify(Stats.DIG_RADIUS, 1.0), 1.2),
		"intake 6: hardness 5 and dig radius x1.2 (%s, %s)" % [intake6.modify(Stats.CARVE_HARDNESS, 1.0), intake6.modify(Stats.DIG_RADIUS, 1.0)])
	var deep2 := RelicSet.new()
	deep2.add(&"deep_tank")
	deep2.add(&"deep_tank")
	check(deep2.modify(Stats.TANK_CAPACITY, 300.0) == 1200.0, "deep tank 2: capacity 1200 (%s)" % deep2.modify(Stats.TANK_CAPACITY, 300.0))
	var wide2 := RelicSet.new()
	wide2.add(&"wide_bore")
	wide2.add(&"wide_bore")
	check(is_equal_approx(wide2.modify(Stats.DIG_RADIUS, 1.0), 1.4), "wide bore 2: 1.4 m (%s)" % wide2.modify(Stats.DIG_RADIUS, 1.0))
	var quick2 := RelicSet.new()
	quick2.add(&"quick_pull")
	quick2.add(&"quick_pull")
	check(is_equal_approx(quick2.modify(Stats.DIG_RATE, 6.0), 9.0), "quick pull 2: 9.0/s (%s)" % quick2.modify(Stats.DIG_RATE, 6.0))
	var reach2 := RelicSet.new()
	reach2.add(&"long_reach")
	reach2.add(&"long_reach")
	check(is_equal_approx(reach2.modify(Stats.REACH, 4.0), 6.0), "long reach 2: 6.0 m (%s)" % reach2.modify(Stats.REACH, 4.0))
	var heavy2 := RelicSet.new()
	heavy2.add(&"heavy_shot")
	heavy2.add(&"heavy_shot")
	check(is_equal_approx(heavy2.modify(Stats.SHOT_RADIUS, 0.5), 0.68), "heavy shot 2: 0.68 m (%s)" % heavy2.modify(Stats.SHOT_RADIUS, 0.5))
	var fast2 := RelicSet.new()
	fast2.add(&"fast_trigger")
	fast2.add(&"fast_trigger")
	check(is_equal_approx(fast2.modify(Stats.FIRE_RATE, 1.0), 1.5), "fast trigger 2: fire rate 1.5 (%s)" % fast2.modify(Stats.FIRE_RATE, 1.0))
	var back2 := RelicSet.new()
	back2.add(&"backdraft")
	back2.add(&"backdraft")
	check(is_equal_approx(back2.modify(Stats.RECOIL, 1.0), 1.7), "backdraft 2: recoil x1.7 (%s)" % back2.modify(Stats.RECOIL, 1.0))

	var fw_sp := SiphonSprayer.new()
	_root.add_child(fw_sp)
	fw_sp.relics.add(&"featherweight")
	fw_sp._rng.seed = 4242
	var fw_free := 0
	for i in 2000:
		fw_sp.tank.held.clear()
		fw_sp.tank.fill(Mat.FOAM, {}, 1)
		var fs := fw_sp.make_shot()
		if fs != null and fs.cost == 0:
			fw_free += 1
	var fw_rate := float(fw_free) / 2000.0
	check(fw_rate >= 0.12 and fw_rate <= 0.18, "featherweight 1: 12-18%% of 2000 shots are free (%d, %.3f)" % [fw_free, fw_rate])
	fw_sp.relics.add(&"featherweight")
	var fw_free2 := 0
	for i in 2000:
		fw_sp.tank.held.clear()
		fw_sp.tank.fill(Mat.FOAM, {}, 1)
		var fs2 := fw_sp.make_shot()
		if fs2 != null and fs2.cost == 0:
			fw_free2 += 1
	var fw_rate2 := float(fw_free2) / 2000.0
	check(fw_rate2 >= 0.20 and fw_rate2 <= 0.34, "featherweight 2: about 26%% of 2000 shots are free (%d, %.3f)" % [fw_free2, fw_rate2])
	fw_sp.queue_free()

	var salv := SiphonSprayer.new()
	_root.add_child(salv)
	salv.relics.add(&"salvo_pump")
	var salvo_pulse := func(units: int) -> void:
		salv.tank.fill(Mat.FOAM, {}, units)
		salv.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO, "removed": {},
			"gained": {Mat.FOAM: units}, "displaced": 0}])
	for i in 5:
		salvo_pulse.call(1)
	check(salv.tank.total() == 5, "salvo pump 1: first 5 pulses yield single (%d)" % salv.tank.total())
	salvo_pulse.call(1)
	check(salv.tank.total() == 7, "salvo pump 1: every 6th pulse doubles (%d)" % salv.tank.total())
	salv.relics.add(&"salvo_pump")
	for i in 4:
		salvo_pulse.call(1)
	check(salv.tank.total() == 11, "salvo pump 2: first 4 pulses yield single (%d)" % salv.tank.total())
	salvo_pulse.call(1)
	check(salv.tank.total() == 13, "salvo pump 2: every 5th pulse doubles (%d)" % salv.tank.total())
	salv.queue_free()

	var fp: Player = load("res://game/player/player.tscn").instantiate()
	fp.is_local = false
	_root.add_child(fp)
	await step(1)
	fp.sprayer.relics.add(&"footing_spray")
	fp.grip = 0.0
	var fp_hit := {"kind": &"terrain", "position": fp.camera.global_position - fp.camera.global_basis.z * 3.0,
		"normal": Vector3.BACK, "collider": null, "material": Mat.FOAM, "units": 1}
	fp.sprayer.relics.emit(&"on_impact", [Shot.stream(Mat.FOAM, {}), fp_hit])
	check(is_equal_approx(fp.grip, Player.GRIP * 0.4), "footing spray 1: a wall 3 m away restores grip to 2.8 (%.2f)" % fp.grip)
	fp.grip = 0.0
	fp.sprayer.relics.add(&"footing_spray")
	fp.sprayer.relics.emit(&"on_impact", [Shot.stream(Mat.FOAM, {}), fp_hit])
	check(is_equal_approx(fp.grip, Player.GRIP * 0.7), "footing spray 2: restores grip to 4.9 (%.2f)" % fp.grip)
	fp.queue_free()

	var soft := RelicSet.new()
	soft.add(&"soft_touch")
	check(is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, true), 1.0 / 1.55)
		and is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, false), 1.0),
		"soft touch 1: built land scale 0.645, unbuilt 1.0 (%f, %f)" % [soft.land_scale(Mat.CONCRETE, 12.0, true), soft.land_scale(Mat.CONCRETE, 12.0, false)])
	soft.add(&"soft_touch")
	check(is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, true), 1.0 / 2.1),
		"soft touch 2: built land scale 0.476 (%f)" % soft.land_scale(Mat.CONCRETE, 12.0, true))
