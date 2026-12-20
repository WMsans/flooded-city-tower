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

	print("the placeholder pool")
	check(Relics.ids().size() == 11, "eleven placeholder relics (%d)" % Relics.ids().size())
	for id in Relics.ids():
		var r := Relics.make(id)
		check(r.id() == id and r.title() != "" and r.blurb() != "" and r.weight() >= 0.0, "%s has a title and a blurb" % id)
	check(Relics.make(&"intake").weight() == 0.0 and Relics.make(&"deep_tank").weight() == 1.0, "intake is dealt by guarantee, not at random")
	for row: Array in [[&"deep_tank", Stats.TANK_CAPACITY, 300.0, 600.0], [&"wide_bore", Stats.DIG_RADIUS, 1.0, 1.15],
			[&"quick_pull", Stats.DIG_RATE, 6.0, 7.5], [&"heavy_shot", Stats.SHOT_RADIUS, 0.5, 0.575],
			[&"fast_trigger", Stats.FIRE_RATE, 1.0, 1.25], [&"backdraft", Stats.RECOIL, 0.6, 0.78],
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
