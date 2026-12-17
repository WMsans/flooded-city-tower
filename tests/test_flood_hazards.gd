# tests/run.sh flood_hazards
# Flood-surface hazards: slicks, shock rings, hot and chilled water, what they do to swimmers and hulls, and that they
# follow the flood.
extends TestLib

const LEVEL := 4.0 ## over the foundation (top y = 2), so all round is open water

var c: CityWorld


func _clear() -> void:
	while not c.hazards.zones.is_empty():
		c.hazards.zones.pop_back().free()


func _swimmer(at: Vector3) -> Player:
	var p := player(c, Vector3(at.x, LEVEL - 1.2, at.z))
	await step(20)
	return p


func _climber(at: Vector3) -> Climber:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = Vector3(at.x, LEVEL - 0.5, at.z)
	return k


## A player held still over the water at `at`, aimed at `target`, with `units` of `mat` carrying `state`.
func _shooter(at: Vector3, target: Vector3, mat: int, state: Dictionary, units := 5) -> Player:
	var p := player(c, at)
	p.active = false
	await step(2)
	p.look_at_point(target)
	p.sprayer.chambers[0].fill(mat, state, units)
	return p


func _reload(p: Player, mat: int, state: Dictionary) -> void:
	p.sprayer.chambers[0].take(Chamber.CAPACITY)
	p.sprayer.chambers[0].fill(mat, state, Nozzles.WIDE_COAT_PULSE) # enough to fire a wide coat


func _run() -> void:
	c = await city()
	c.flood.level = LEVEL

	print("fuel shot makes a slick, a burning shot lights it")
	var target := Vector3(-20.0, LEVEL, 0.0)
	var p: Player = await _shooter(Vector3(-16.0, LEVEL + 1.0, 0.0), target, Mat.FUEL, {})
	check(p.sprayer.spray_once(), "fuel fired")
	await wait(0.6)
	check(c.hazards.zones.size() == 1 and c.hazards.zones[0].kind == &"slick" and not c.hazards.zones[0].burning,
		"one unlit slick (%d zones)" % c.hazards.zones.size())
	check(c.bodies.all().is_empty(), "fuel makes no raft")
	_reload(p, Mat.RUBBLE, {"temperature": 600.0, "fire_strength": 1.0})
	check(p.sprayer.spray_once(), "burning rubble fired")
	await wait(0.6)
	check(c.hazards.zones.size() == 1 and c.hazards.zones[0].burning, "the slick is burning")
	check(c.hazards.zones[0].life <= FloodHazards.SLICK_BURN, "and burns out within SLICK_BURN")
	_clear()

	print("wide coat: liquid carriers make hazards on open water, solids nothing")
	p.sprayer.add_nozzle(&"wide_coat")
	p.sprayer.cycle_nozzle()
	p.global_position = Vector3(-20.0, LEVEL - 0.6, 0.0)
	await step(2)
	p.look_at_point(Vector3(-21.0, LEVEL, 0.0))
	_reload(p, Mat.FOAM, {})
	p.sprayer.spray_once()
	check(c.hazards.zones.is_empty() and c.bodies.all().is_empty(), "a foam cone builds nothing on water")
	_reload(p, Mat.WATER, {"charge": 1.0})
	p.sprayer.spray_once()
	check(c.hazards.zones.size() == 1 and c.hazards.zones[0].kind == &"shock", "a charged water cone makes a shock zone")
	_reload(p, Mat.FUEL, {})
	p.sprayer.spray_once()
	check(c.hazards.zones.size() == 2 and c.hazards.zones[1].kind == &"slick", "a fuel cone makes a slick")
	p.queue_free()
	_clear()

	print("kinds, merging, at()")
	var at := Vector3(-20.0, LEVEL, 0.0)
	c.hazards.add(at, Mat.WATER, {})
	c.hazards.add(at, Mat.RUBBLE, {"charge": 1.0})
	check(c.hazards.zones.is_empty(), "plain water and solids make no zone")
	c.hazards.add(at, Mat.FUEL, {"charge": 1.0})
	check(c.hazards.at(at).charge == 0.0, "only a shock zone carries charge")
	c.hazards.add(at + Vector3(1.5, 0.0, 0.0), Mat.FUEL, {})
	check(c.hazards.zones.size() == 1, "same kind within radius merges")
	c.hazards.add(at, Mat.WATER, {"temperature": 90.0})
	c.hazards.add(at + Vector3(10.0, 0.0, 0.0), Mat.WATER, {"frost": 1.0})
	check(c.hazards.zones.size() == 3 and c.hazards.zones[1].kind == &"hot" and c.hazards.zones[2].kind == &"chill",
		"hot and chill water are their own kinds")
	var felt := c.hazards.at(at + Vector3(0.0, -1.0, 0.0))
	check(felt.oil > 0.5 and felt.temperature > FloodHazards.HOT and not felt.burning and felt.charge == 0.0,
		"at() feels the oil and the heat: %s" % felt)
	check(c.hazards.at(at + Vector3(0.0, -5.0, 0.0)).oil == 0.0 and c.hazards.at(at + Vector3(0.0, 2.0, 0.0)).oil == 0.0
		and c.hazards.at(at + Vector3(5.0, 0.0, 0.0)).oil == 0.0, "nothing is felt deep under, above or beside")
	_clear()

	print("a climber swimming through a burning slick burns")
	at = Vector3(-20.0, LEVEL, -6.0)
	c.hazards.add(at, Mat.FUEL, {"fire_strength": 1.0})
	var k := _climber(at)
	check(await until(1.0, func() -> bool: return k.chem.burning > ChemBody.WRITE), "climber gains burning (%.2f)" % k.chem.burning)
	await step(30)
	check(k.health < Climber.HEALTH, "and is hurt by it (hp=%.1f)" % k.health)
	k.queue_free()
	_clear()

	print("a burning climber lights an unlit slick")
	c.hazards.add(at, Mat.FUEL, {})
	k = _climber(at)
	k.chem.wet = 0.0
	k.chem.add(&"burning", 1.0)
	check(await until(1.0, func() -> bool: return c.hazards.zones[0].burning), "slick lit by a burning body")
	k.queue_free()
	_clear()

	print("charged water stuns a swimming climber")
	at = Vector3(-20.0, LEVEL, 6.0)
	k = _climber(at)
	await step(20)
	check(k.mode == Climber.SWIM, "climber swims (mode=%d)" % k.mode)
	c.hazards.add(at, Mat.WATER, {"charge": 1.0})
	check(await until(1.0, func() -> bool: return k.mode == Climber.STUNNED), "shock zone stuns it (mode=%d)" % k.mode)
	await wait(FloodHazards.SHOCK_LIFE)
	check(c.hazards.zones.is_empty(), "the shock zone is gone after 2 s")
	k.queue_free()

	print("hot water scalds 5 a second")
	at = Vector3(-20.0, LEVEL, 12.0)
	var sw: Player = await _swimmer(at)
	check(sw.state == Player.SWIM and sw.health == 100.0, "player swims unhurt")
	c.hazards.add(at, Mat.WATER, {"temperature": 90.0})
	await step(120)
	check(absf((100.0 - sw.health) - 10.0) <= 1.5, "about 10 damage in 2 s (%.1f)" % (100.0 - sw.health))
	_clear()

	print("chilled water freezes")
	check(sw.chem.frozen == 0.0, "not frozen yet")
	c.hazards.add(at, Mat.WATER, {"frost": 1.0})
	check(await until(1.0, func() -> bool: return sw.chem.frozen > ChemBody.WRITE), "swimmer gains frozen (%.2f)" % sw.chem.frozen)
	sw.queue_free()
	_clear()

	print("a floating hull takes the zone's state at the contact")
	at = Vector3(-20.0, LEVEL, -14.0)
	var raft := c.bodies.spawn(at, 0.7, Mat.TIMBER)
	await wait(1.0)
	c.hazards.add(raft.global_position, Mat.FUEL, {"fire_strength": 1.0})
	var frag := c.bodies.fragment_of(raft)
	check(await until(8.0, func() -> bool: return frag.is_burning()), "a timber raft in a burning slick catches")
	_clear()
	c.hazards.add(raft.global_position + Vector3(1.0, 0.0, 0.0), Mat.FUEL, {})
	check(await until(1.0, func() -> bool: return c.hazards.zones[0].burning), "a burning hull lights a slick it touches")
	raft.queue_free()
	_clear()

	print("fire spreads between slicks that overlap")
	at = Vector3(-20.0, LEVEL, -22.0)
	c.hazards.add(at, Mat.FUEL, {})
	c.hazards.add(at + Vector3(3.0, 0.0, 0.0), Mat.FUEL, {})
	c.hazards.add(at, Mat.RUBBLE, {"fire_strength": 1.0})
	check(await until(1.0, func() -> bool: return c.hazards.zones.size() == 2 and c.hazards.zones[1].burning),
		"the second slick catches from the first")
	_clear()

	print("at most MAX_ZONES, oldest first out")
	for i in 40:
		c.hazards.add(Vector3(-60.0 + i * 5.0, LEVEL, 30.0), Mat.FUEL, {})
	check(c.hazards.zones.size() == FloodHazards.MAX_ZONES and FloodHazards.MAX_ZONES == 32, "40 zones leave 32 (%d)" % c.hazards.zones.size())
	check(is_equal_approx(c.hazards.zones[0].position.x, -60.0 + 8 * 5.0), "the oldest are the ones gone")

	print("zones follow the flood")
	check(is_equal_approx(c.hazards.zones[0].global_position.y, LEVEL), "on the water")
	c.flood.rise_to(LEVEL + 3.0, 0.3)
	await wait(0.6)
	check(c.hazards.zones.all(func(z: Node3D) -> bool: return is_equal_approx(z.global_position.y, c.flood.level))
		and is_equal_approx(c.flood.level, LEVEL + 3.0), "risen with the flood (y=%.2f)" % c.hazards.zones[0].global_position.y)
