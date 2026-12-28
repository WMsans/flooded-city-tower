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
		and base.radius == 0.5 and base.cost == 1 and base.cost_scale == 1.0 and base.speed == 26.0 and base.gravity == 14.0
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
	check(Relics.ids().size() == 38, "thirty-eight relics in the catalog so far (%d)" % Relics.ids().size())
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

	var soft := RelicSet.new()
	soft.add(&"soft_touch")
	check(is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, true), 1.0 / 1.55)
		and is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, false), 1.0),
		"soft touch 1: built land scale 0.645, unbuilt 1.0 (%f, %f)" % [soft.land_scale(Mat.CONCRETE, 12.0, true), soft.land_scale(Mat.CONCRETE, 12.0, false)])
	soft.add(&"soft_touch")
	check(is_equal_approx(soft.land_scale(Mat.CONCRETE, 12.0, true), 1.0 / 2.1),
		"soft touch 2: built land scale 0.476 (%f)" % soft.land_scale(Mat.CONCRETE, 12.0, true))

	print("uncommon tier metadata")
	var uncommon_meta := {
		&"mix_catalyst": ["Mix Catalyst", "More materials in tank = bigger, faster spray."],
		&"altitude_amp": ["Altitude Amplifier", "Higher altitude boosts reach and shot speed."],
		&"magnetic_bore": ["Magnetic Bore", "Siphoning yanks nearby shards and relics in."],
		&"ember_cadence": ["Ember Cadence", "Every Nth shot arrives superheated and burning."],
		&"rime_cadence": ["Rime Cadence", "Every Nth shot arrives deeply frosted."],
		&"arc_cadence": ["Arc Cadence", "Every Nth shot arrives live-charged."],
		&"flash_set": ["Flash-Set", "Wet soft sprays harden instantly into Permafrost."],
		&"siphon_momentum": ["Siphon Momentum", "Sustained digging ramps speed and bore size."],
		&"thermal_siphon": ["Thermal Siphon", "Siphoning live elements supercharges spray."],
		&"draft_stabilizer": ["Draft Stabilizer", "Spraying anchors you against Cyclone wind."],
		&"airbrake_siphon": ["Airbrake Siphon", "Siphoning mid-air brakes your fall."],
		&"rebound_charge": ["Rebound Charge", "Rubber and Steam launches supercharge next shots."],
	}
	for id: StringName in uncommon_meta:
		var ur := Relics.make(id)
		check(ur != null and ur.tier() == &"uncommon" and ur.color() == Relics.TIER_COLOR[&"uncommon"]
			and ur.title() == uncommon_meta[id][0] and ur.blurb() == uncommon_meta[id][1],
			"%s: uncommon tier, green, title and blurb verbatim" % id)

	print("uncommon tier effects")
	var u_mix := SiphonSprayer.new()
	_root.add_child(u_mix)
	u_mix.relics.add(&"mix_catalyst")
	u_mix.tank.fill(Mat.FOAM, {}, 4)
	u_mix.tank.fill(Mat.TIMBER, {}, 3)
	u_mix.tank.fill(Mat.STEEL, {}, 2)
	check(is_equal_approx(u_mix.stat(Stats.SHOT_RADIUS, 0.5), 0.65) and is_equal_approx(u_mix.stat(Stats.FIRE_RATE, 1.0), 1.36),
		"mix catalyst 1 with 3 materials: radius x1.3, fire rate x1.36 (%.3f, %.3f)" % [u_mix.stat(Stats.SHOT_RADIUS, 0.5), u_mix.stat(Stats.FIRE_RATE, 1.0)])
	u_mix.relics.add(&"mix_catalyst")
	check(is_equal_approx(u_mix.stat(Stats.SHOT_RADIUS, 0.5), 0.8) and is_equal_approx(u_mix.stat(Stats.FIRE_RATE, 1.0), 1.72),
		"mix catalyst 2 with 3 materials: radius x1.6, fire rate x1.72 (%.3f, %.3f)" % [u_mix.stat(Stats.SHOT_RADIUS, 0.5), u_mix.stat(Stats.FIRE_RATE, 1.0)])
	u_mix.queue_free()

	var u_ember := RelicSet.new()
	u_ember.add(&"ember_cadence")
	var u_ember_shots: Array[Shot] = []
	for i in 8:
		var es := Shot.stream(Mat.FOAM, {})
		u_ember.emit(&"on_shot", [es])
		u_ember_shots.append(es)
	check(u_ember_shots.slice(0, 7).all(func(s: Shot) -> bool: return not s.state.has(&"temperature"))
		and is_equal_approx(float(u_ember_shots[7].state.get(&"temperature", 0.0)), 750.0)
		and is_equal_approx(float(u_ember_shots[7].state.get(&"fire_strength", 0.0)), 1.0),
		"ember cadence 1: shot 8 carries 750 C and fire_strength 1.0")
	u_ember.add(&"ember_cadence")
	for i in 5:
		u_ember.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	var u_ember_sixth := Shot.stream(Mat.FOAM, {})
	u_ember.emit(&"on_shot", [u_ember_sixth])
	check(is_equal_approx(float(u_ember_sixth.state.get(&"temperature", 0.0)), 750.0),
		"ember cadence 2: every 6th shot burns")

	var u_rime := RelicSet.new()
	u_rime.add(&"rime_cadence")
	for i in 7:
		u_rime.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	var u_rime_eighth := Shot.stream(Mat.FOAM, {})
	u_rime.emit(&"on_shot", [u_rime_eighth])
	check(is_equal_approx(float(u_rime_eighth.state.get(&"frost", 0.0)), 1.0)
		and is_equal_approx(float(u_rime_eighth.state.get(&"temperature", 0.0)), -20.0),
		"rime cadence 1: 8th shot frost 1.0 at -20 C")
	u_rime.add(&"rime_cadence")
	for i in 5:
		u_rime.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	var u_rime_sixth := Shot.stream(Mat.FOAM, {})
	u_rime.emit(&"on_shot", [u_rime_sixth])
	check(is_equal_approx(float(u_rime_sixth.state.get(&"frost", 0.0)), 1.0),
		"rime cadence 2: every 6th shot frosts")

	var u_arc := RelicSet.new()
	u_arc.add(&"arc_cadence")
	for i in 9:
		u_arc.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	var u_arc_tenth := Shot.stream(Mat.FOAM, {})
	u_arc.emit(&"on_shot", [u_arc_tenth])
	check(is_equal_approx(float(u_arc_tenth.state.get(&"charge", 0.0)), 1.0),
		"arc cadence 1: 10th shot charge 1.0")
	u_arc.add(&"arc_cadence")
	for i in 6:
		u_arc.emit(&"on_shot", [Shot.stream(Mat.FOAM, {})])
	var u_arc_seventh := Shot.stream(Mat.FOAM, {})
	u_arc.emit(&"on_shot", [u_arc_seventh])
	check(is_equal_approx(float(u_arc_seventh.state.get(&"charge", 0.0)), 1.0),
		"arc cadence 2: every 7th shot is charged")

	var u_reb_sp := SiphonSprayer.new()
	_root.add_child(u_reb_sp)
	u_reb_sp.relics.add(&"rebound_charge")
	u_reb_sp.tank.fill(Mat.FOAM, {}, 10)
	u_reb_sp.relics.emit(&"on_bounce", [&"rubber"])
	var u_reb_ok := true
	for i in 3:
		var rs := u_reb_sp.make_shot()
		if rs == null or not is_equal_approx(rs.radius, 0.9) or rs.cost != 0 or u_reb_sp.tank.total() != 10:
			u_reb_ok = false
	check(u_reb_ok, "rebound charge 1: next 3 shots radius x1.8 and cost 0 (tank left %d)" % u_reb_sp.tank.total())
	var u_reb_plain := u_reb_sp.make_shot()
	check(u_reb_plain != null and is_equal_approx(u_reb_plain.radius, 0.5) and u_reb_plain.cost == 1 and u_reb_sp.tank.total() == 9,
		"rebound charge 1: the 4th shot is normal (r=%.2f, cost=%d, left=%d)" % [u_reb_plain.radius, u_reb_plain.cost, u_reb_sp.tank.total()])
	u_reb_sp.relics.add(&"rebound_charge")
	u_reb_sp.tank.fill(Mat.FOAM, {}, 10)
	u_reb_sp.relics.emit(&"on_bounce", [&"steam"])
	var u_reb2 := 0
	for i in 5:
		var rs2 := u_reb_sp.make_shot()
		if rs2 != null and is_equal_approx(rs2.radius, 0.9) and rs2.cost == 0:
			u_reb2 += 1
	check(u_reb2 == 5, "rebound charge 2: steam bounce charges 5 shots (%d)" % u_reb2)
	u_reb_sp.queue_free()

	var u_mom := SiphonSprayer.new()
	_root.add_child(u_mom)
	u_mom.relics.add(&"siphon_momentum")
	for i in 100:
		u_mom.step(0.1, true, false)
		u_mom._physics_process(0.1)
	check(is_equal_approx(u_mom.stat(Stats.DIG_RADIUS, 1.0), 1.5)
		and is_equal_approx(u_mom.stat(Stats.FIRE_RATE, 1.0), 1.5),
		"siphon momentum 1: 10 s continuous siphoning -> dig radius and fire rate x1.5 (%.3f, %.3f)" % [u_mom.stat(Stats.DIG_RADIUS, 1.0), u_mom.stat(Stats.FIRE_RATE, 1.0)])
	for i in 30:
		u_mom.step(0.1, false, false)
		u_mom._physics_process(0.1)
	check(is_equal_approx(u_mom.stat(Stats.DIG_RADIUS, 1.0), 1.0)
		and is_equal_approx(u_mom.stat(Stats.FIRE_RATE, 1.0), 1.0),
		"siphon momentum 1: back to base 3 s after stopping (%.3f, %.3f)" % [u_mom.stat(Stats.DIG_RADIUS, 1.0), u_mom.stat(Stats.FIRE_RATE, 1.0)])
	u_mom.queue_free()

	var uc := await city()
	var up := player(uc, Vector3(0, 2.1, 0))
	up.active = false
	await step(1)
	uc.flood.level = 0.0
	up.sprayer.relics.add(&"altitude_amp")
	up.global_position = Vector3(0, 80, 0)
	check(is_equal_approx(up.sprayer.stat(Stats.REACH, 4.0), 6.0)
		and is_equal_approx(up.sprayer.stat(Stats.SHOT_SPEED, 26.0), 39.0),
		"altitude amp 1 at +80 m: reach and shot speed x1.5 (%.2f, %.2f)" % [up.sprayer.stat(Stats.REACH, 4.0), up.sprayer.stat(Stats.SHOT_SPEED, 26.0)])
	up.global_position = Vector3(0, 0, 0)
	check(is_equal_approx(up.sprayer.stat(Stats.REACH, 4.0), 4.0)
		and is_equal_approx(up.sprayer.stat(Stats.SHOT_SPEED, 26.0), 26.0),
		"altitude amp 1 at the waterline: unchanged (%.2f, %.2f)" % [up.sprayer.stat(Stats.REACH, 4.0), up.sprayer.stat(Stats.SHOT_SPEED, 26.0)])
	up.sprayer.relics.add(&"altitude_amp")
	up.global_position = Vector3(0, 80, 0)
	check(is_equal_approx(up.sprayer.stat(Stats.REACH, 4.0), 4.0 * 1.85)
		and is_equal_approx(up.sprayer.stat(Stats.SHOT_SPEED, 26.0), 26.0 * 1.85),
		"altitude amp 2 at +80 m: full boost +85%% (%.2f, %.2f)" % [up.sprayer.stat(Stats.REACH, 4.0), up.sprayer.stat(Stats.SHOT_SPEED, 26.0)])

	up.sprayer.relics.reset()
	up.global_position = Vector3(-4, 2.1, 0)
	await step(2)
	up.sprayer.relics.add(&"magnetic_bore")
	var u_shard := uc.debris.spawn_piece(up.camera.global_position + Vector3(5, 0, 0), Mat.STEEL)
	await step(1)
	var u_shard_d0 := u_shard.global_position.distance_to(up.camera.global_position)
	up.sprayer.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO, "removed": {}, "gained": {}, "displaced": 0}])
	await step(8)
	var u_shard_d1 := u_shard.global_position.distance_to(up.camera.global_position)
	check(u_shard_d1 < u_shard_d0 - 0.2,
		"magnetic bore 1: a shard 5 m away moves toward the nozzle on a pulse (%.2f -> %.2f)" % [u_shard_d0, u_shard_d1])
	if is_instance_valid(u_shard):
		u_shard.queue_free()
	await step(1)

	up.sprayer.relics.reset()
	uc.world.build_box(Transform3D(Basis(), Vector3(0, 4.0, -6.0)), Vector3(1.5, 2.0, 1.0), Mat.CONCRETE, true)
	await settle(uc.world)
	up.global_position = Vector3(0, 2.1, -3.0)
	up.velocity = Vector3.ZERO
	await step(2)
	up.look_at_point(Vector3(0, 4.0, -5.0))
	await step(2)
	var u_wall_hit: Dictionary = uc.world.raycast(up.camera.global_position, -up.camera.global_basis.z, 4.0)
	up.sprayer.relics.add(&"flash_set")
	empty_tank(up)
	stock(up, Mat.RUBBLE, 1, {"wetness": 1.0})
	check(up.sprayer.spray_once(), "flash-set: wet rubble shot fired")
	check(await until(1.0, func() -> bool: return up.sprayer._projectiles.is_empty()), "flash-set: shot landed")
	await wait(0.3)
	await settle(uc.world)
	var u_flash_hit: Dictionary = uc.world.raycast(up.camera.global_position, -up.camera.global_basis.z, 5.0)
	check(not u_flash_hit.is_empty() and int(u_flash_hit.get("material", -1)) == Mat.PERMAFROST,
		"flash-set 1: a wet rubble shot leaves Permafrost (hit=%s)" % [u_flash_hit.get("material", -1)])

	up.sprayer.relics.reset()
	uc.world.build_box(Transform3D(Basis(), Vector3(4, 4.0, -4.0)), Vector3(1.0, 1.0, 1.0), Mat.RUBBLE, true)
	await settle(uc.world)
	uc.world.add_element_sphere(Vector3(4, 4.0, -4.0), 1.6, {"temperature": 300.0}, 8.0, 20.0)
	check(await until(4.0, func() -> bool: return uc.world.get_chemistry(Vector3(4, 4.0, -4.0)).temperature > 200.0),
		"thermal siphon: the block heats to 300 C (%.0f)" % uc.world.get_chemistry(Vector3(4, 4.0, -4.0)).temperature)
	up.global_position = Vector3(4, 2.1, -1.0)
	await step(2)
	up.look_at_point(Vector3(4, 4.0, -3.2))
	await step(2)
	up.sprayer.relics.add(&"thermal_siphon")
	empty_tank(up)
	var u_hot_gain := up.sprayer.siphon_once()
	check(u_hot_gain > 0, "thermal siphon: siphoning the hot block takes material (%d)" % u_hot_gain)
	check(is_equal_approx(up.sprayer.stat(Stats.FIRE_RATE, 1.0), 1.3)
		and is_equal_approx(up.sprayer.stat(Stats.REACH, 4.0), 4.8),
		"thermal siphon 1: fire rate x1.3 and reach x1.2 (%.2f, %.2f)" % [up.sprayer.stat(Stats.FIRE_RATE, 1.0), up.sprayer.stat(Stats.REACH, 4.0)])
	up.sprayer.relics.emit(&"on_tick", [5.5])
	check(is_equal_approx(up.sprayer.stat(Stats.FIRE_RATE, 1.0), 1.3), "thermal siphon 1: still boosted after 5.5 s")
	up.sprayer.relics.emit(&"on_tick", [0.6])
	check(is_equal_approx(up.sprayer.stat(Stats.FIRE_RATE, 1.0), 1.0)
		and is_equal_approx(up.sprayer.stat(Stats.REACH, 4.0), 4.0),
		"thermal siphon 1: expires after 6 s (%.2f, %.2f)" % [up.sprayer.stat(Stats.FIRE_RATE, 1.0), up.sprayer.stat(Stats.REACH, 4.0)])

	up.sprayer.relics.reset()
	up.global_position = Vector3(0, 2.1, 3)
	up.velocity = Vector3.ZERO
	await step(2)
	var u_wind := WindCone.new()
	u_wind.strength = 600.0
	u_wind.length = 10.0
	u_wind.angle = 80.0
	_root.add_child(u_wind)
	u_wind.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), up.global_position + Vector3(-3, 1, 0))
	u_wind.blowing = true
	await wait(0.25)
	var u_push_full := (up.get("_blown") as Vector3).length()
	check(u_push_full > 0.5, "draft stabilizer: wind pushes the player before the relic (%.2f)" % u_push_full)
	up.sprayer.relics.add(&"draft_stabilizer")
	up.sprayer.spraying = true
	await wait(0.15)
	var u_push_anchored := (up.get("_blown") as Vector3).length()
	check(is_equal_approx(u_push_anchored / u_push_full, 1.0 / 1.8),
		"draft stabilizer 1: wind push while spraying x0.556 (%.3f of %.3f)" % [u_push_anchored / u_push_full, u_push_full])
	up.sprayer.spraying = false
	u_wind.queue_free()
	await step(2)

	var u_drop := Vector3(0, 40, 0)
	var u_normal := player(uc, u_drop)
	u_normal.active = false
	await step(1)
	u_normal.global_position = u_drop
	u_normal.velocity = Vector3.ZERO
	u_normal.active = true
	await step(60)
	var u_norm_vy := absf(u_normal.velocity.y)
	u_normal.queue_free()
	await step(2)
	var u_braked := player(uc, u_drop)
	u_braked.active = false
	await step(1)
	u_braked.global_position = u_drop
	u_braked.velocity = Vector3.ZERO
	u_braked.sprayer.relics.add(&"airbrake_siphon")
	u_braked.intent = {"move": Vector2.ZERO, "jump": false, "sprint": false, "dive": false, "siphon": true, "spray": false}
	u_braked.sprayer.siphoning = true
	u_braked.active = true
	await step(60)
	var u_brake_vy := absf(u_braked.velocity.y)
	u_braked.queue_free()
	await step(2)
	check(u_norm_vy > 20.0 and is_equal_approx(u_brake_vy / u_norm_vy, 1.0 / 1.55),
		"airbrake siphon 1: airborne siphon fall speed x0.645 after 1 s (%.2f / %.2f = %.3f)" % [u_brake_vy, u_norm_vy, u_brake_vy / u_norm_vy])

	print("rare tier metadata")
	var rare_meta := {
		&"mortar": ["Mortar", "Fires massive lobbed artillery globs."],
		&"jet": ["Jet", "High-velocity beam with fierce recoil."],
		&"wide_coat": ["Wide Coat", "Paints wide thin surface veneers."],
		&"spanning_ribbon": ["Spanning Ribbon", "Extrudes solid bridges across mid-air gaps."],
		&"scatter_cluster": ["Scatter Cluster", "Splits every spray into a wide multi-pellet fan."],
		&"ricochet_glob": ["Ricochet Glob", "Shots bounce off walls, painting stepping-pads."],
		&"echo_nozzle": ["Echo Nozzle", "Fires free delayed phantom echo shots."],
		&"alchemist_press": ["Alchemist's Press", "Transmutes soft rubble into Foam, Rubber, or Oil."],
	}
	for id: StringName in rare_meta:
		var rr := Relics.make(id)
		check(rr != null and rr.tier() == &"rare" and rr.color() == Relics.TIER_COLOR[&"rare"]
			and rr.title() == rare_meta[id][0] and rr.blurb() == rare_meta[id][1],
			"%s: rare tier, gold, title and blurb verbatim" % id)

	print("rare tier effects")
	var r_mortar2 := RelicSet.new()
	r_mortar2.add(&"mortar")
	r_mortar2.add(&"mortar")
	var r_mshot := Shot.stream(Mat.FOAM, {})
	r_mortar2.emit(&"on_shot", [r_mshot])
	check(is_equal_approx(r_mshot.radius, 0.5 * 2.35), "mortar 2: radius x2.35 (%.3f)" % r_mshot.radius)
	var r_jet2 := RelicSet.new()
	r_jet2.add(&"jet")
	r_jet2.add(&"jet")
	var r_jshot := Shot.stream(Mat.FOAM, {})
	r_jet2.emit(&"on_shot", [r_jshot])
	check(is_equal_approx(r_jshot.speed, 26.0 * 2.1) and is_equal_approx(r_jshot.recoil, 0.6 * 3.1),
		"jet 2: speed x2.1 and recoil x3.1 (%.2f, %.3f)" % [r_jshot.speed, r_jshot.recoil])
	var r_coat2 := RelicSet.new()
	r_coat2.add(&"wide_coat")
	r_coat2.add(&"wide_coat")
	var r_wshot := Shot.stream(Mat.FOAM, {})
	r_coat2.emit(&"on_shot", [r_wshot])
	check(is_equal_approx(r_wshot.veneer_scale, 3.8), "wide coat 2: veneer_scale 3.8 (%.2f)" % r_wshot.veneer_scale)
	var r_mj := RelicSet.new()
	r_mj.add(&"mortar")
	r_mj.add(&"jet")
	r_mj.add(&"jet")
	var r_mj_shot := Shot.stream(Mat.FOAM, {})
	r_mj.emit(&"on_shot", [r_mj_shot])
	var r_jm := RelicSet.new()
	r_jm.add(&"jet")
	r_jm.add(&"jet")
	r_jm.add(&"mortar")
	var r_jm_shot := Shot.stream(Mat.FOAM, {})
	r_jm.emit(&"on_shot", [r_jm_shot])
	check(r_mj_shot.trajectory == &"cannonball" and r_jm_shot.trajectory == &"cannonball"
		and is_equal_approx(r_mj_shot.recoil, r_jm_shot.recoil)
		and is_equal_approx(r_mj_shot.recoil, 0.6 * 1.6 * 3.1),
		"cannonball recoil is order-independent at jet 2 (%.3f == %.3f)" % [r_mj_shot.recoil, r_jm_shot.recoil])
	var r_rib1 := RelicSet.new()
	r_rib1.add(&"spanning_ribbon")
	var r_rs1 := Shot.stream(Mat.FOAM, {})
	r_rib1.emit(&"on_shot", [r_rs1])
	r_rib1.add(&"spanning_ribbon")
	var r_rs2 := Shot.stream(Mat.FOAM, {})
	r_rib1.emit(&"on_shot", [r_rs2])
	check(is_equal_approx(r_rs1.ribbon_len, 8.0) and is_equal_approx(r_rs2.ribbon_len, 12.0),
		"spanning ribbon 1/2: ribbon_len 8/12 (%.1f, %.1f)" % [r_rs1.ribbon_len, r_rs2.ribbon_len])
	var r_sc1 := RelicSet.new()
	r_sc1.add(&"scatter_cluster")
	var r_ss1 := Shot.stream(Mat.FOAM, {})
	r_ss1.cost = 4
	r_sc1.emit(&"on_shot", [r_ss1])
	r_sc1.add(&"scatter_cluster")
	var r_ss2 := Shot.stream(Mat.FOAM, {})
	r_ss2.cost = 4
	r_sc1.emit(&"on_shot", [r_ss2])
	check(r_ss1.pellets == 3 and r_ss2.pellets == 5
		and is_equal_approx(r_ss1.cost_scale, 1.5) and is_equal_approx(r_ss2.cost_scale, 1.5)
		and is_equal_approx(r_ss1.copy().cost_scale, 1.5),
		"scatter cluster 1/2: pellets 3/5 and cost x1.5 (scales %.2f, %.2f)" % [r_ss1.cost_scale, r_ss2.cost_scale])
	var r_sc_sp := SiphonSprayer.new()
	_root.add_child(r_sc_sp)
	r_sc_sp.relics.add(&"scatter_cluster")
	r_sc_sp.tank.fill(Mat.FOAM, {}, 1)
	var r_sc_shot := r_sc_sp.make_shot()
	check(r_sc_shot != null and r_sc_shot.pellets == 3 and r_sc_shot.cost == 2,
		"scatter cluster 1 through make_shot: pellets 3, base cost 1 rounds to 2 (cost %d)" % r_sc_shot.cost)
	r_sc_sp.queue_free()
	var r_ms_a := SiphonSprayer.new()
	_root.add_child(r_ms_a)
	r_ms_a.relics.add(&"mortar")
	r_ms_a.relics.add(&"scatter_cluster")
	r_ms_a.tank.fill(Mat.FOAM, {}, 1)
	var r_ms_a_shot := r_ms_a.make_shot()
	r_ms_a.queue_free()
	var r_ms_b := SiphonSprayer.new()
	_root.add_child(r_ms_b)
	r_ms_b.relics.add(&"scatter_cluster")
	r_ms_b.relics.add(&"mortar")
	r_ms_b.tank.fill(Mat.FOAM, {}, 1)
	var r_ms_b_shot := r_ms_b.make_shot()
	r_ms_b.queue_free()
	check(r_ms_a_shot != null and r_ms_b_shot != null and r_ms_a_shot.cost == 6 and r_ms_b_shot.cost == 6
		and r_ms_a_shot.pellets == 3 and r_ms_b_shot.pellets == 3,
		"mortar + scatter cost is order-independent through make_shot (mortar first %d, scatter first %d)" % [r_ms_a_shot.cost, r_ms_b_shot.cost])
	var r_sc_free := SiphonSprayer.new()
	_root.add_child(r_sc_free)
	r_sc_free.relics.add(&"scatter_cluster")
	r_sc_free.relics.add(&"rebound_charge")
	r_sc_free.tank.fill(Mat.FOAM, {}, 3)
	r_sc_free.relics.emit(&"on_bounce", [&"rubber"])
	var r_sc_free_shot := r_sc_free.make_shot()
	check(r_sc_free_shot != null and r_sc_free_shot.cost == 0 and r_sc_free_shot.pellets == 3 and r_sc_free.tank.total() == 3,
		"scatter + free shot: cost stays 0 and tank untouched (cost %d, left %d)" % [r_sc_free_shot.cost, r_sc_free.tank.total()])
	r_sc_free.queue_free()
	var r_ric2 := RelicSet.new()
	r_ric2.add(&"ricochet_glob")
	r_ric2.add(&"ricochet_glob")
	var r_ric_shot := Shot.stream(Mat.FOAM, {})
	r_ric2.emit(&"on_shot", [r_ric_shot])
	check(r_ric_shot.bounces == 2, "ricochet glob 2: bounces 2 (%d)" % r_ric_shot.bounces)

	up.sprayer.relics.reset()
	empty_tank(up)
	up.global_position = Vector3(0, 2.1, 0)
	up.velocity = Vector3.ZERO
	await step(2)
	up.look_at_point(up.camera.global_position + Vector3(0, 20, -10))
	await step(2)
	stock(up, Mat.FOAM, 5)
	up.sprayer.relics.add(&"echo_nozzle")
	check(up.sprayer.spray_once(), "echo nozzle 1: shot fired")
	check(up.sprayer._pending_echoes.size() == 1 and up.sprayer.tank.total() == 4
		and is_equal_approx(float(up.sprayer._pending_echoes[0].delay), 0.15)
		and (up.sprayer._pending_echoes[0].shot as Shot).cost == 0
		and is_equal_approx((up.sprayer._pending_echoes[0].shot as Shot).radius, 0.35),
		"echo nozzle 1: one free phantom 0.15 s later at 0.7x radius")
	var r_echo_fired := func() -> bool:
		if not up.sprayer._pending_echoes.is_empty():
			return false
		for pr: Dictionary in up.sprayer._projectiles:
			if is_equal_approx((pr.shot as Shot).radius, 0.35):
				return true
		return false
	check(await until(0.4, r_echo_fired), "echo nozzle 1: the phantom fires later at 0.7x radius")
	check(up.sprayer.tank.total() == 4, "echo nozzle 1: the phantom costs no tank (%d)" % up.sprayer.tank.total())

	var r_ap1 := SiphonSprayer.new()
	_root.add_child(r_ap1)
	r_ap1.relics.add(&"alchemist_press")
	r_ap1.tank.fill(Mat.RUBBLE, {"wetness": 1.0}, 8)
	r_ap1.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO,
		"removed": {Mat.RUBBLE: 8}, "gained": {Mat.RUBBLE: 8}, "displaced": 0}])
	check(r_ap1.tank.amount_of(Mat.FOAM) == 1 and r_ap1.tank.amount_of(Mat.RUBBLE) == 7 and r_ap1.tank.total() == 8,
		"alchemist's press 1: 15%% of 8 rubble units becomes foam (foam %d, rubble %d)" % [r_ap1.tank.amount_of(Mat.FOAM), r_ap1.tank.amount_of(Mat.RUBBLE)])
	r_ap1.queue_free()

	var r_ap2 := SiphonSprayer.new()
	_root.add_child(r_ap2)
	r_ap2.relics.add(&"alchemist_press")
	r_ap2.tank.fill(Mat.RUBBLE, {"wetness": 1.0}, 8)
	for i in 11:
		r_ap2.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO,
			"removed": {}, "gained": {Mat.RUBBLE: 1}, "displaced": 0}])
	check(r_ap2.tank.amount_of(Mat.RUBBER) == 0, "alchemist's press 1: no Rubber before the 12th pulse")
	r_ap2.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO,
		"removed": {}, "gained": {Mat.RUBBLE: 1}, "displaced": 0}])
	check(r_ap2.tank.amount_of(Mat.RUBBER) == 1, "alchemist's press 1: the 12th wet pulse condenses 1 Rubber (%d)" % r_ap2.tank.amount_of(Mat.RUBBER))
	r_ap2.queue_free()

	var r_ap3 := SiphonSprayer.new()
	_root.add_child(r_ap3)
	r_ap3.relics.add(&"alchemist_press")
	r_ap3.tank.fill(Mat.RUBBLE, {"temperature": 500.0}, 8)
	for i in 12:
		r_ap3.relics.emit(&"on_siphon", [{"source": &"terrain", "point": Vector3.ZERO,
			"removed": {}, "gained": {Mat.RUBBLE: 1}, "displaced": 0}])
	check(r_ap3.tank.amount_of(Mat.FUEL) == 1 and r_ap3.tank.amount_of(Mat.RUBBER) == 0,
		"alchemist's press 1: the 12th hot pulse condenses 1 Fuel/Oil (fuel %d, rubber %d)" % [r_ap3.tank.amount_of(Mat.FUEL), r_ap3.tank.amount_of(Mat.RUBBER)])
	r_ap3.queue_free()

	var chaotic_city := await city()
	var cp := player(chaotic_city, Vector3(0, 2.1, 0))
	cp.active = false
	await step(2)

	print("chaotic tier metadata")
	var chaotic_meta := {
		&"overpressure": ["Overpressure", "Huge fast builds\u2014with violent kickback."],
		&"volatile_sparks": ["Volatile Sparks", "Giant fast tank\u2014impacts shower live sparks."],
		&"slick_surge": ["Slick Surge", "Hyper cadence & raft thrust\u2014wet slippery builds."],
		&"skyhook_recoil": ["Skyhook Recoil", "Spray downward mid-air to rocket-fly\u2014harder falls."],
		&"compactor_core": ["Compactor Core", "Auto-hardens builds to Concrete\u2014cannot seed rafts."],
		&"blast_core": ["Blast-Core", "Double Oil explosions\u2014shots periodically drip Oil."],
	}
	for id: StringName in chaotic_meta:
		var cr := Relics.make(id)
		check(cr != null and cr.tier() == &"chaotic" and cr.color() == Relics.TIER_COLOR[&"chaotic"]
			and cr.title() == chaotic_meta[id][0] and cr.blurb() == chaotic_meta[id][1],
			"%s: chaotic tier, purple, title and blurb verbatim" % id)

	print("chaotic tier effects")
	var c_over := RelicSet.new()
	c_over.add(&"overpressure")
	check(is_equal_approx(c_over.modify(Stats.SHOT_RADIUS, 0.5), 0.8)
		and is_equal_approx(c_over.modify(Stats.FIRE_RATE, 1.0), 1.4)
		and is_equal_approx(c_over.modify(Stats.RECOIL, 1.0), 2.8),
		"overpressure 1: radius x1.6, fire rate x1.4, recoil x2.8 (%.3f, %.3f, %.3f)" % [
			c_over.modify(Stats.SHOT_RADIUS, 0.5), c_over.modify(Stats.FIRE_RATE, 1.0), c_over.modify(Stats.RECOIL, 1.0)])
	c_over.add(&"overpressure")
	check(is_equal_approx(c_over.modify(Stats.SHOT_RADIUS, 0.5), 0.5 * 1.9)
		and is_equal_approx(c_over.modify(Stats.FIRE_RATE, 1.0), 1.6)
		and is_equal_approx(c_over.modify(Stats.RECOIL, 1.0), 2.8 * 2.8),
		"overpressure 2: radius x1.9, fire rate x1.6, recoil x7.84 (%.3f, %.3f, %.3f)" % [
			c_over.modify(Stats.SHOT_RADIUS, 0.5), c_over.modify(Stats.FIRE_RATE, 1.0), c_over.modify(Stats.RECOIL, 1.0)])

	var c_vol := RelicSet.new()
	c_vol.add(&"volatile_sparks")
	check(is_equal_approx(c_vol.modify(Stats.TANK_CAPACITY, 300.0), 540.0)
		and is_equal_approx(c_vol.modify(Stats.SHOT_SPEED, 26.0), 39.0),
		"volatile sparks 1: capacity x1.8, shot speed x1.5 (%.1f, %.1f)" % [
			c_vol.modify(Stats.TANK_CAPACITY, 300.0), c_vol.modify(Stats.SHOT_SPEED, 26.0)])
	var v_timber := Vector3(-4, 4.0, 4.0)
	chaotic_city.world.build_box(Transform3D(Basis(), v_timber), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	await settle(chaotic_city.world)
	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"volatile_sparks")
	cp.sprayer.relics.emit(&"on_impact", [Shot.stream(Mat.FOAM, {}), {"kind": &"terrain", "position": v_timber,
		"normal": Vector3.UP, "collider": chaotic_city.world, "material": Mat.FOAM, "units": 1}])
	check(await until(2.0, func() -> bool: return chaotic_city.world.get_chemistry(v_timber).burning),
		"volatile sparks 1: an impact stamps 500 C / fire 0.8 and sets dry timber burning (%.0f C, burning=%s)" % [
			chaotic_city.world.get_chemistry(v_timber).temperature, chaotic_city.world.get_chemistry(v_timber).burning])
	chaotic_city.world.dig_box(Transform3D(Basis(), v_timber), Vector3(1.1, 1.1, 1.1), 250, true)
	await settle(chaotic_city.world)

	var c_slick := RelicSet.new()
	c_slick.add(&"slick_surge")
	check(is_equal_approx(c_slick.modify(Stats.FIRE_RATE, 1.0), 1.7)
		and is_equal_approx(c_slick.modify(Stats.RECOIL, 1.0), 1.6),
		"slick surge 1: fire rate x1.7, recoil x1.6 (%.2f, %.2f)" % [
			c_slick.modify(Stats.FIRE_RATE, 1.0), c_slick.modify(Stats.RECOIL, 1.0)])
	var slick_at := Vector3(4, 4, 6)
	chaotic_city.world.build_box(Transform3D(Basis(), slick_at), Vector3(1.5, 1.5, 0.5), Mat.CONCRETE, true)
	await settle(chaotic_city.world)
	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"slick_surge")
	cp.sprayer.relics.emit(&"on_impact", [Shot.stream(Mat.FOAM, {}), {"kind": &"terrain", "position": slick_at,
		"normal": Vector3.FORWARD, "collider": chaotic_city.world, "material": Mat.FOAM, "units": 1}])
	check(await until(1.0, func() -> bool: return chaotic_city.world.get_chemistry(slick_at).wetness >= 0.6),
		"slick surge 1: a sprayed solid reads wetness >= 0.6 (%.2f)" % chaotic_city.world.get_chemistry(slick_at).wetness)
	await wait(5.0)
	var wet5: float = chaotic_city.world.get_chemistry(slick_at).wetness
	check(wet5 >= 0.6, "slick surge 1: still wet ~5.5 s after impact (%.2f)" % wet5)

	var c_sky := RelicSet.new()
	c_sky.add(&"skyhook_recoil")
	check(is_equal_approx(c_sky.land_scale(Mat.CONCRETE, 12.0, false), 1.3)
		and is_equal_approx(c_sky.land_scale(Mat.FOAM, 12.0, false), 1.0),
		"skyhook recoil 1: landing on concrete scales fall damage x1.3, foam x1.0 (%.2f, %.2f)" % [
			c_sky.land_scale(Mat.CONCRETE, 12.0, false), c_sky.land_scale(Mat.FOAM, 12.0, false)])
	check(is_equal_approx(c_sky.land_scale(Mat.ICE, 12.0, false), 1.0)
		and is_equal_approx(c_sky.land_scale(Mat.GLASS, 12.0, false), 1.0)
		and is_equal_approx(c_sky.land_scale(-1, 12.0, false), 1.0),
		"skyhook recoil 1: ice, glass and unknown surfaces stay x1.0 (%.2f, %.2f, %.2f)" % [
			c_sky.land_scale(Mat.ICE, 12.0, false), c_sky.land_scale(Mat.GLASS, 12.0, false),
			c_sky.land_scale(-1, 12.0, false)])
	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"skyhook_recoil")
	cp.global_position = Vector3(0, 40, 0)
	cp.rotation = Vector3.ZERO
	cp.camera.rotation.x = deg_to_rad(-60.0)
	cp.velocity = Vector3.ZERO
	empty_tank(cp)
	stock(cp, Mat.FOAM, 2)
	await step(1)
	check(cp.sprayer.spray_once(), "skyhook 1: airborne downward shot fired")
	check(cp.velocity.y > 0.5, "skyhook 1: spraying down at pitch -60 while airborne pushes upward (vy=%.2f)" % cp.velocity.y)
	cp.camera.rotation.x = 0.0
	await until(3.0, func() -> bool: return cp.sprayer._projectiles.is_empty())

	var c_comp := RelicSet.new()
	c_comp.add(&"compactor_core")
	check(is_equal_approx(c_comp.modify(Stats.SHOT_RADIUS, 0.5), 0.75),
		"compactor core 1: shot radius x1.5 (%.3f)" % c_comp.modify(Stats.SHOT_RADIUS, 0.5))
	chaotic_city.world.build_box(Transform3D(Basis(), Vector3(-3, 4, 6)), Vector3(1.2, 1.2, 0.5), Mat.CONCRETE, true)
	chaotic_city.world.build_box(Transform3D(Basis(), Vector3(0, 4, 6)), Vector3(1.2, 1.2, 0.5), Mat.CONCRETE, true)
	await settle(chaotic_city.world)
	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"compactor_core")
	cp.global_position = Vector3(-3, 2.1, 2.5)
	cp.rotation = Vector3.ZERO
	cp.velocity = Vector3.ZERO
	await step(2)
	cp.look_at_point(Vector3(-3, 4, 5.5))
	await step(2)
	empty_tank(cp)
	stock(cp, Mat.FOAM, 1)
	check(cp.sprayer.spray_once(), "compactor core 1: foam shot fired at wall")
	check(await until(1.0, func() -> bool: return cp.sprayer._projectiles.is_empty()), "compactor core 1: foam shot landed")
	await settle(chaotic_city.world)
	var foam_hit: Dictionary = chaotic_city.world.raycast(cp.camera.global_position, -cp.camera.global_basis.z, 6.0)
	check(int(foam_hit.get("material", -1)) == Mat.TIMBER,
		"compactor core 1: a foam shot builds Timber (%d)" % int(foam_hit.get("material", -1)))
	cp.global_position = Vector3(0, 2.1, 2.5)
	await step(2)
	cp.look_at_point(Vector3(0, 4, 5.5))
	await step(2)
	empty_tank(cp)
	stock(cp, Mat.TIMBER, 1)
	check(cp.sprayer.spray_once(), "compactor core 1: timber shot fired at wall")
	check(await until(1.0, func() -> bool: return cp.sprayer._projectiles.is_empty()), "compactor core 1: timber shot landed")
	await settle(chaotic_city.world)
	var timber_hit: Dictionary = chaotic_city.world.raycast(cp.camera.global_position, -cp.camera.global_basis.z, 6.0)
	check(int(timber_hit.get("material", -1)) == Mat.CONCRETE,
		"compactor core 1: a timber shot builds Concrete (%d)" % int(timber_hit.get("material", -1)))
	cp.global_position = Vector3(6.8, 2.1, 4.0)
	await step(2)
	cp.look_at_point(Vector3(13.0, 0.0, 4.0))
	await step(2)
	var sea_bodies := chaotic_city.bodies.all().size()
	empty_tank(cp)
	stock(cp, Mat.FOAM, 1)
	check(cp.sprayer.spray_once(), "compactor core 1: shot fired at bare sea")
	check(await until(2.0, func() -> bool: return cp.sprayer._projectiles.is_empty()), "compactor core 1: sea shot landed")
	await wait(0.3)
	check(chaotic_city.bodies.all().size() == sea_bodies, "compactor core 1: a shot on bare sea spawns no raft (%d -> %d)" % [
		sea_bodies, chaotic_city.bodies.all().size()])

	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"blast_core")
	cp.global_position = Vector3(0, 2.1, 0)
	await step(2)
	var boom_at := Vector3(4, 2.1, 0)
	check(is_equal_approx(chaotic_city.blast._radius_scale(boom_at), 2.0)
		and is_equal_approx(chaotic_city.blast._impulse_scale(boom_at, cp), 2.0),
		"blast core 1: blast radius and launch impulse x2.0 within 10 m (%.2f, %.2f)" % [
			chaotic_city.blast._radius_scale(boom_at), chaotic_city.blast._impulse_scale(boom_at, cp)])
	cp.global_position = Vector3(60, 2.1, 0)
	await step(2)
	check(is_equal_approx(chaotic_city.blast._radius_scale(boom_at), 1.0)
		and is_equal_approx(chaotic_city.blast._impulse_scale(boom_at, cp), 1.0),
		"blast core 1: no boost beyond 10 m (%.2f, %.2f)" % [
			chaotic_city.blast._radius_scale(boom_at), chaotic_city.blast._impulse_scale(boom_at, cp)])
	cp.sprayer.relics.add(&"blast_core")
	cp.global_position = Vector3(0, 2.1, 0)
	await step(2)
	check(is_equal_approx(chaotic_city.blast._radius_scale(boom_at), 2.4)
		and is_equal_approx(chaotic_city.blast._impulse_scale(boom_at, cp), 2.4),
		"blast core 2: blast radius and launch impulse x2.4 (%.2f, %.2f)" % [
			chaotic_city.blast._radius_scale(boom_at), chaotic_city.blast._impulse_scale(boom_at, cp)])
	chaotic_city.world.build_box(Transform3D(Basis(), Vector3(-4, 4, -6)), Vector3(1.5, 1.5, 0.5), Mat.CONCRETE, true)
	await settle(chaotic_city.world)
	cp.sprayer.relics.reset()
	cp.sprayer.relics.add(&"blast_core")
	var oil_center := Vector3(-4, 4, -6)
	var oil_hit := {"kind": &"terrain", "position": oil_center, "normal": Vector3.FORWARD,
		"collider": chaotic_city.world, "material": Mat.FOAM, "units": 1}
	var blast_shots: Array[Shot] = []
	for i in 6:
		var bs := Shot.stream(Mat.FOAM, {})
		cp.sprayer.relics.emit(&"on_shot", [bs])
		blast_shots.append(bs)
	for i in 5:
		cp.sprayer.relics.emit(&"on_impact", [blast_shots[i], oil_hit])
	await wait(0.3)
	var oil_at_five := float(chaotic_city.world.get_chemistry(oil_center).get("oil", 0.0))
	cp.sprayer.relics.emit(&"on_impact", [blast_shots[5], oil_hit])
	check(await until(1.5, func() -> bool: return float(chaotic_city.world.get_chemistry(oil_center).get("oil", 0.0)) >= 0.45),
		"blast core 1: the 6th shot stamps oil 0.5 on impact (%.2f)" % float(chaotic_city.world.get_chemistry(oil_center).get("oil", 0.0)))
	check(oil_at_five < 0.1, "blast core 1: no oil before the 6th shot (%.2f)" % oil_at_five)

	print("extreme stacks")
	var ex_sp := SiphonSprayer.new()
	_root.add_child(ex_sp)
	for i in 15:
		ex_sp.relics.add(&"deep_tank")
	ex_sp._sync_capacity()
	check(ex_sp.tank.capacity > 0 and ex_sp.tank.capacity <= SiphonSprayer.MAX_CAPACITY,
		"15x Deep Tank: capacity positive and <= MAX_CAPACITY (%d)" % ex_sp.tank.capacity)
	ex_sp.queue_free()
	cp.sprayer.relics.reset()
	for i in 10:
		cp.sprayer.relics.add(&"scatter_cluster")
	for i in 10:
		cp.sprayer.relics.add(&"echo_nozzle")
	cp.global_position = Vector3(0, 30, 0)
	cp.rotation = Vector3.ZERO
	cp.camera.rotation.x = 0
	cp.velocity = Vector3.ZERO
	await step(2)
	cp.look_at_point(cp.camera.global_position + Vector3(0, 20, -10))
	await step(2)
	empty_tank(cp)
	stock(cp, Mat.STEEL, 10)
	check(cp.sprayer.spray_once(), "10x Scatter + 10x Echo fired")
	var peak := cp.sprayer._projectiles.size()
	var seen_nodes := {}
	for pr: Dictionary in cp.sprayer._projectiles:
		seen_nodes[pr.node] = true
	await until(1.8, func() -> bool:
		peak = maxi(peak, cp.sprayer._projectiles.size())
		for pr: Dictionary in cp.sprayer._projectiles:
			seen_nodes[pr.node] = true
		return false)
	check(peak <= Shot.MAX_PROJECTILES and seen_nodes.size() <= Shot.MAX_PROJECTILES,
		"10x Scatter + 10x Echo: at most 18 projectiles from one pull (peak=%d, total=%d)" % [peak, seen_nodes.size()])
	var wb_sp := SiphonSprayer.new()
	_root.add_child(wb_sp)
	for i in 20:
		wb_sp.relics.add(&"wide_bore")
	check(is_equal_approx(wb_sp.dig_radius(), 5.0), "20x Wide Bore: dig radius 5.0 m (%.2f)" % wb_sp.dig_radius())
	for i in 5:
		wb_sp.relics.add(&"wide_bore")
	check(is_equal_approx(wb_sp.dig_radius(), SiphonSprayer.DIG_CAP),
		"25x Wide Bore: soft cap clamps dig radius at 5.5 m (%.2f)" % wb_sp.dig_radius())
	wb_sp.queue_free()
	cp.sprayer.relics.reset()
	for id in Relics.ids():
		cp.sprayer.relics.add(id)
	check(cp.sprayer.relics.items.size() == 38, "all 38 relics held once (%d)" % cp.sprayer.relics.items.size())
	cp.global_position = Vector3(-6.0, 2.1, 0.0)
	cp.rotation = Vector3.ZERO
	cp.camera.rotation.x = 0
	cp.velocity = Vector3.ZERO
	await step(2)
	cp.look_at_point(Vector3(20.0, 3.0, 0.0))
	await step(2)
	for i in 100:
		empty_tank(cp)
		stock(cp, Mat.STEEL, 30)
		cp.sprayer.spray_once()
		await step(1)
	await wait(1.2)
	check(cp.sprayer.relics.items.size() == 38, "100 sprays with all 38 relics held once: no script errors")

	print("bloody burn")
	var p := player(uc, Vector3(0, 2.1, 0))
	p.active = false
	await step(1)
	p.heal_full()
	var bb := Relics.make(&"bloody_burn")
	check(bb != null and bb.title() == "Bloody Burn" and bb.blurb() == "Restores 10 HP every minute.", "bloody_burn metadata")
	check(is_zero_approx(bb.weight()), "bloody_burn never rolls at random (weight 0)")
	check(bb.color().is_equal_approx(Color(0.95, 0.32, 0.22)), "bloody_burn uses ember-crimson color")
	p.sprayer.relics.add(&"bloody_burn")
	# Review Focus 1a: timer stays reset while at full HP (must not bank a heal before injury)
	p.sprayer.relics.emit(&"on_tick", [59.0])
	p.hurt(35.0)
	p.sprayer.relics.emit(&"on_tick", [5.0])
	check(is_equal_approx(p.health, 65.0), "bloody_burn does not bank time at full HP")
	# Review Focus 1b: heals 10 HP after 60 s injured, without clearing exposure
	p.exposure.cold = 0.4
	p.sprayer.relics.emit(&"on_tick", [55.0])
	check(is_equal_approx(p.health, 75.0), "bloody_burn restores 10 HP at 60 s")
	check(is_equal_approx(p.exposure.cold, 0.4), "bloody_burn leaves active cold exposure intact")
	# Stacking scales linearly (2 stacks -> +20 HP)
	p.sprayer.relics.add(&"bloody_burn")
	p.sprayer.relics.emit(&"on_tick", [60.0])
	check(is_equal_approx(p.health, 95.0), "2 stacks restore 20 HP")
	p.sprayer.relics.emit(&"on_tick", [60.0])
	check(is_equal_approx(p.health, Player.MAX_HEALTH), "heal clamps at MAX_HEALTH")
	# Review Focus 1c: never revives a dead player
	p.state = Player.DEAD
	p.health = 0.0
	p.sprayer.relics.emit(&"on_tick", [60.0])
	check(p.state == Player.DEAD and is_zero_approx(p.health), "bloody_burn never heals a dead player")
	p.queue_free()
	cp.queue_free()
	up.queue_free()
