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


class ToCone extends Relic:
	func id() -> StringName: return &"t_cone"
	func on_shot(shot: Shot) -> void: shot.delivery = &"cone"


class ToGlob extends Relic:
	func id() -> StringName: return &"t_glob"
	func on_shot(shot: Shot) -> void: shot.delivery = &"glob"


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
	both.add_relic(ToCone.new())
	both.add_relic(ToGlob.new())
	var shot := Shot.stream(Mat.FOAM, {})
	both.emit(&"on_shot", [shot])
	check(shot.delivery == &"glob", "with two delivery relics the last to set it wins (%s)" % shot.delivery)
	check(Shot.stream(Mat.FOAM, {}).delivery == &"shot" and shot.radius == 0.5 and shot.cost == 1 and shot.speed == 26.0
		and shot.gravity == 14.0 and shot.cooldown == 0.08 and shot.recoil == 0.6, "the base shot is the Stream")
	live.reset()
	check(live.items.is_empty() and live.modify(Stats.DIG_RADIUS, 1.0) == 1.0, "reset leaves no relics")
	check(Relics.make(&"nope") == null, "an unknown id makes nothing")
