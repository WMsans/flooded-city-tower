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


## A player held still over the water at `at`, aimed at `target`, with `units` of `mat` carrying `state`.
func _shooter(at: Vector3, target: Vector3, mat: int, state: Dictionary, units := 5) -> Player:
	var p := player(c, at)
	p.active = false
	await step(2)
	p.look_at_point(target)
	stock(p, mat, units, state)
	return p


func _reload(p: Player, mat: int, state: Dictionary) -> void:
	empty_tank(p)
	stock(p, mat, Nozzles.WIDE_COAT_PULSE, state) # enough for a wide coat to paint


func _run() -> void:
	c = await city()
	c.flood.level = LEVEL

	print("fuel shot makes a slick, a burning shot detonates it")
	check(is_equal_approx(FloodHazards.SLICK_LIFE, 90.0), "slick life is 90 s (%.1f)" % FloodHazards.SLICK_LIFE)
	var target := Vector3(-20.0, LEVEL, 0.0)
	var slick_booms: Array[Dictionary] = []
	c.world.exploded.connect(func(at: Vector3, r: float, _info: Dictionary) -> void:
		slick_booms.append({"at": at, "radius": r}))
	var p: Player = await _shooter(Vector3(-16.0, LEVEL + 1.0, 0.0), target, Mat.FUEL, {})
	check(p.sprayer.spray_once(), "fuel fired")
	await wait(0.6)
	check(c.hazards.zones.size() == 1 and c.hazards.zones[0].kind == &"slick" and not c.hazards.zones[0].burning,
		"one unlit slick (%d zones)" % c.hazards.zones.size())
	check(c.bodies.all().is_empty(), "fuel makes no raft")
	slick_booms.clear()
	_reload(p, Mat.RUBBLE, {"temperature": 600.0, "fire_strength": 1.0})
	check(p.sprayer.spray_once(), "burning rubble fired")
	await wait(0.6)
	check(slick_booms.size() == 1 and is_equal_approx(slick_booms[0].radius, 4.0) and c.hazards.zones.is_empty(),
		"lit slick explodes once at radius 4.0 and clears (booms=%d, zones=%d)" % [slick_booms.size(), c.hazards.zones.size()])
	_clear()

	print("wide coat: liquid carriers make hazards on open water, solids nothing")
	p.sprayer.relics.add(&"wide_coat")
	p.global_position = Vector3(-20.0, LEVEL - 0.6, 0.0)
	await step(2)
	p.look_at_point(Vector3(-21.0, LEVEL, 0.0))
	_reload(p, Mat.FOAM, {})
	p.sprayer.spray_once()
	await until(1.0, func() -> bool: return p.sprayer._projectiles.is_empty())
	check(c.hazards.zones.is_empty() and c.bodies.all().is_empty(), "a foam cone builds nothing on water")
	_reload(p, Mat.WATER, {"charge": 1.0})
	p.sprayer.spray_once()
	await until(1.0, func() -> bool: return p.sprayer._projectiles.is_empty())
	check(c.hazards.zones.size() == 1 and c.hazards.zones[0].kind == &"shock", "a charged water cone makes a shock zone")
	_reload(p, Mat.FUEL, {})
	p.sprayer.spray_once()
	await until(1.0, func() -> bool: return p.sprayer._projectiles.is_empty())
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

	print("a lit slick explodes on a swimmer instead of burning")
	at = Vector3(-20.0, LEVEL, -6.0)
	slick_booms.clear()
	var sw: Player = await _swimmer(at)
	c.hazards.add(at, Mat.FUEL, {"fire_strength": 1.0})
	await step(4)
	check(slick_booms.size() == 1 and c.hazards.zones.is_empty() and sw.health < 100.0,
		"lit slick explodes once and hurts swimmer (booms=%d, hp=%.1f)" % [slick_booms.size(), sw.health])
	sw.queue_free()
	_clear()

	print("a burning swimmer detonates an unlit slick")
	slick_booms.clear()
	c.hazards.add(at, Mat.FUEL, {})
	sw = await _swimmer(at)
	sw.chem.wet = 0.0
	sw.chem.add(&"burning", 1.0)
	check(await until(1.0, func() -> bool: return slick_booms.size() == 1 and c.hazards.zones.is_empty()),
		"slick detonated by a burning body")
	sw.queue_free()
	_clear()

	print("charged water charges a swimmer and clears")
	at = Vector3(-20.0, LEVEL, 6.0)
	sw = await _swimmer(at)
	check(sw.state == Player.SWIM, "player swims (state=%d)" % sw.state)
	c.hazards.add(at, Mat.WATER, {"charge": 1.0})
	check(await until(1.0, func() -> bool: return sw.chem.charged > ChemBody.WRITE), "shock zone charges it (%.2f)" % sw.chem.charged)
	await wait(FloodHazards.SHOCK_LIFE)
	check(c.hazards.zones.is_empty(), "the shock zone is gone after 2 s")
	sw.queue_free()

	print("hot water scalds 5 a second")
	at = Vector3(-20.0, LEVEL, 12.0)
	sw = await _swimmer(at)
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
	c.hazards.add(raft.global_position, Mat.WATER, {"temperature": 90.0})
	var frag := c.bodies.fragment_of(raft)
	check(await until(4.0, func() -> bool: return frag.get_temperature() > 40.0), "a timber raft in a hot zone warms")
	_clear()
	slick_booms.clear()
	c.world.add_element_sphere(raft.global_position, 0.8, {"temperature": 700.0, "fire_strength": 1.0}, 1.0, 10.0)
	check(await until(4.0, func() -> bool: return frag.is_burning()), "raft catches fire")
	c.hazards.add(raft.global_position + Vector3(1.0, 0.0, 0.0), Mat.FUEL, {})
	check(await until(1.0, func() -> bool: return slick_booms.size() == 1 and c.hazards.zones.is_empty()),
		"a burning hull detonates a slick it touches")
	if is_instance_valid(raft):
		raft.queue_free()
	_clear()

	print("overlapping slicks chain-detonate when lit")
	at = Vector3(-20.0, LEVEL, -22.0)
	slick_booms.clear()
	c.hazards.add(at, Mat.FUEL, {})
	c.hazards.add(at + Vector3(3.0, 0.0, 0.0), Mat.FUEL, {})
	c.hazards.add(at, Mat.RUBBLE, {"fire_strength": 1.0})
	check(await until(1.0, func() -> bool: return slick_booms.size() == 2 and c.hazards.zones.is_empty()),
		"the second slick chain-detonates from the first (booms=%d)" % slick_booms.size())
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
