# tests/run.sh down
# Permadeath and falls: what kills ends the run and nothing brings the body back; a landing hurts by how hard what is
# landed on is, deep water breaks any fall, and players and mutants land by the same rule.
extends TestLib

const TOP := 2.5 ## the top of the floors laid on the foundation
const STEEL := Vector3(-4, TOP, 4)
const RUBBLE := Vector3(4, TOP, 4)
const HIGH := 4.3 ## m: lands at 14 m/s, over steel's safe speed and under rubble's

var c: CityWorld


## A player dropped `height` onto `floor_at`, once it has landed, swum or died.
func drop(floor_at: Vector3, height: float) -> Player:
	var p := player(c, floor_at + Vector3.UP * height)
	await until(4.0, func() -> bool: return p.state == Player.DEAD or p.is_on_floor() or p.state == Player.SWIM)
	await step(3)
	return p


## How much health a climber knocked off 6 m above `floor_at` lands with.
func dropped_climber(floor_at: Vector3) -> float:
	var k: Climber = load("res://game/mutants/climber.tscn").instantiate()
	k.city = c
	k.idle = true
	_root.add_child(k)
	k.global_position = floor_at + Vector3.UP * 6.0
	await wait(2.5)
	var left := k.health
	k.queue_free()
	return left


## A live, active player at `at`, walking on and spraying, killed by what `kill` does to it: dead is dead. It lies still,
## sprays no more and dies once.
func dies_of(what: String, at: Vector3, kill: Callable, dive := false) -> void:
	var p := player(c, at)
	var deaths := [0, 0] # how often it died, and what the tank held the first time
	p.died.connect(func(_p: Player) -> void:
		if deaths[0] == 0:
			deaths[1] = p.sprayer.chambers[0].amount
		deaths[0] += 1)
	p.sprayer.chambers[0].fill(Mat.FOAM, {}, Chamber.CAPACITY)
	p.health = 1.0
	p.intent = {"move": Vector2(0, -1), "jump": false, "dive": dive, "spray": true}
	kill.call(p)
	await until(4.0, func() -> bool: return deaths[0] > 0)
	var lay := p.global_position
	await wait(1.0)
	check(p.state == Player.DEAD and deaths[0] == 1, "%s kills once and for good (state %d, died %d times)" % [what, p.state, deaths[0]])
	check(p.global_position == lay and p.sprayer.chambers[0].amount == deaths[1],
		"and the body neither moves nor sprays (%.2f m, %d units)" % [p.global_position.distance_to(lay), deaths[1] - p.sprayer.chambers[0].amount])
	p.queue_free()


func _run() -> void:
	print("the rule")
	check(Fall.hurt(20.0, 1, false) < Fall.hurt(20.0, 5, false), "soft ground hurts less than hard")
	check(Fall.hurt(40.0, 5, true) == 0.0, "deep water breaks any fall")
	check(Fall.hurt(8.0, 5, false) == 0.0 and Fall.hurt(11.0, 3, false) == 0.0 and is_equal_approx(Fall.hurt(12.0, 3, false), 8.0),
		"free up to the surface's safe speed, then 8 health a m/s")
	check(Fall.hurt(20.0, 255, false) == Fall.hurt(20.0, 5, false), "the unbreakable is as hard as steel")

	c = await city()
	c.world.build_box(Transform3D(Basis(), STEEL + Vector3.DOWN * 0.25), Vector3(2, 0.25, 2), Mat.STEEL, true)
	c.world.build_box(Transform3D(Basis(), RUBBLE + Vector3.DOWN * 0.25), Vector3(2, 0.25, 2), Mat.RUBBLE, true)
	await settle(c.world)

	print("20 m onto steel")
	var clock := RunClock.new()
	_root.add_child(clock)
	var state := RunState.new()
	state.clock = clock
	_root.add_child(state)
	var ends := []
	state.lost.connect(func(why: StringName) -> void: ends.append(why))
	var p := player(c, STEEL + Vector3.UP * 20.0)
	state.watch_player(p)
	check(await until(4.0, func() -> bool: return p.state == Player.DEAD), "it dies (health %.0f)" % p.health)
	check(ends == [&"died"], "and the run is lost (%s)" % [ends])
	var fell_at := p.global_position
	p.hurt(100.0)
	await wait(1.0)
	check(p.state == Player.DEAD and p.health == 0.0 and p.global_position == fell_at and ends.size() == 1,
		"it stays dead where it fell, and is lost once")
	p.queue_free()

	print("every way of dying")
	await dies_of("drowning", Vector3(20, -3, 20), func(p: Player) -> void: p._under = Player.BREATH, true)
	await dies_of("fire", Vector3(0, 2.1, -4), func(p: Player) -> void: p.chem.add(&"burning", 1.0))
	await dies_of("charge", Vector3(4, 2.1, -4), func(p: Player) -> void: p.chem.add(&"charged", 1.0))
	await dies_of("a fall", STEEL + Vector3.UP * 20.0, func(_p: Player) -> void: pass)

	print("mid-mantle")
	c.world.build_box(Transform3D(Basis(), Vector3(-6, 2.75, -3)), Vector3(1.5, 0.75, 1), Mat.CONCRETE, true) # a 1.5 m ledge
	await settle(c.world)
	p = player(c, Vector3(-6, 2.1, 0))
	p.intent = {"move": Vector2(0, -1), "jump": true}
	await until(3.0, func() -> bool: return p._mantle != null and p._mantle.is_running())
	p.hurt(100.0)
	var caught := p.global_position
	await wait(0.6)
	check(caught.y < 3.4 and p.global_position == caught, "a body killed pulling itself up stays where it was (%.2f m on)" % p.global_position.distance_to(caught))
	p.queue_free()

	print("by the surface")
	p = await drop(STEEL, HIGH)
	check(p.health < 100.0 and p.health > 0.0, "%.1f m onto steel hurts (%.0f)" % [HIGH, p.health])
	p.queue_free()
	p = await drop(RUBBLE, HIGH)
	check(p.health == 100.0, "and onto rubble is free (%.0f)" % p.health)
	p.queue_free()

	print("a jump")
	p = await drop(STEEL, 0.05)
	var stood := p.global_position.y
	p.intent = {"move": Vector2.ZERO, "jump": true}
	await step(20)
	var rose := p.global_position.y - stood
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await wait(1.2)
	check(rose > 1.0 and p.is_on_floor() and p.health == 100.0, "%.1f m up and down onto steel costs nothing (%.0f)" % [rose, p.health])
	p.queue_free()

	print("loose decks")
	for deck: Array in [[Mat.RUBBLE, true], [Mat.STEEL, false]]:
		var spot := Vector3(20, 6, -20)
		c.world.build_box(Transform3D(Basis(), spot), Vector3(1.5, 0.5, 1.5), deck[0], true)
		await settle(c.world)
		var body := c.bodies.tear_box(Transform3D(Basis(), spot), Vector3(1.5, 0.5, 1.5), 250)
		body.freeze = true
		await step(5)
		var mesh := body.get_node(^"VoxelMesh") as MeshInstance3D
		var top := (body.global_transform * mesh.get_aabb()).end.y
		p = await drop(Vector3(spot.x, top, spot.z), HIGH)
		check(p.floor_collider() == body and (p.health == 100.0) == deck[1], "a deck of %s %s (%.0f)" % [Mat.set_().materials[deck[0]].resource_name, "cushions" if deck[1] else "hurts", p.health])
		p.queue_free()
		body.queue_free()
		await step(3)

	print("deep water")
	c.flood.level = TOP + 3.0
	p = player(c, STEEL + Vector3.UP * 20.0)
	await wait(3.0)
	check(p.health == 100.0, "the same 20 m onto steel under 3 m of it is free (%.0f)" % p.health)
	p.queue_free()
	c.flood.level = 0.0

	print("mutants")
	var on_steel := await dropped_climber(STEEL)
	var on_rubble := await dropped_climber(RUBBLE)
	check(on_steel < Climber.HEALTH and on_rubble == Climber.HEALTH, "6 m hurts a climber on steel, not on rubble (%.0f, %.0f)" % [on_steel, on_rubble])
