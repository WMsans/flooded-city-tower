# tests/run.sh hand
# The hand: never lifts what holds you up.
extends TestLib

var c: CityWorld
var p: Player
var hand: GameHand


func put(at: Vector3, size: Vector3, mass := 100.0) -> RigidBody3D:
	var b := box(at, mass, size)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.1
	b.physics_material_override = pm
	return b


func stand(at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	await wait(0.8)


func grab_at(target: Vector3) -> bool:
	hand.release()
	p.look_at_point(target)
	await step(2)
	return hand.grab()


## Turns the player's gaze to `target` over `seconds`, as a person would: a held thing swings, it is not flung.
func turn_to(target: Vector3, seconds := 0.8) -> void:
	var from := p.camera.global_position - p.camera.global_basis.z * 3.0
	var n := int(seconds * 60.0)
	for i in n:
		p.look_at_point(from.lerp(target, float(i + 1) / n))
		await physics_frame


func clear() -> void:
	hand.release()
	for n in _root.get_children():
		if n is RigidBody3D:
			n.queue_free()
	await step(3)


func _run() -> void:
	c = await city()
	p = player(c, Vector3(0, 2.1, 0))
	hand = p.hand
	var refusals := [0]
	hand.refused.connect(func() -> void: refusals[0] += 1)
	await wait(0.5)
	check(hand is GameHand and hand.bonds == c.bonds and hand.camera == p.camera, "every player has a hand")
	check(not hand.blueprints_enabled and hand.save_blueprint(box(Vector3(0, 9, 9))) == {}, "no blueprints")

	print("what holds you up")
	var plank := put(Vector3(0, 2.25, -1), Vector3(2, 0.3, 4))
	await stand(Vector3(0, 2.6, 0))
	check(not await grab_at(Vector3(0, 2.3, -2.5)) and refusals[0] == 1, "the plank you stand on is refused")
	await clear()
	var crate := put(Vector3(0, 2.5, -4), Vector3(1, 1, 1))
	var other := put(Vector3(0, 2.5, -1), Vector3(1, 1, 1))
	plank = put(Vector3(0, 3.15, -2.5), Vector3(1.6, 0.3, 4.2))
	await rest([crate, other, plank])
	await stand(Vector3(0, 3.5, -2.5))
	await rest([crate, other, plank])
	var under := Support.chain(p, c.bonds)
	check(under.has(crate) and under.has(other), "a plank on two crates: both hold the player up (%d)" % under.size())
	check(not await grab_at(Vector3(0, 2.4, -4.55)), "and the crate under it is refused")
	await clear()
	var raft := put(Vector3(4, 2.3, 0), Vector3(4, 0.3, 4), 300.0)
	var lying := put(Vector3(5, 2.75, 1.4), Vector3(0.6, 0.6, 0.6), 20.0)
	await stand(Vector3(3.5, 2.6, -0.5))
	check(await grab_at(lying.global_position), "a crate lying on your raft can be lifted")
	hand.adjust_distance(1.0)
	await wait(0.5)
	check(hand.is_holding(), "and stays in the hand")
	await clear()

	print("poling")
	raft = put(Vector3(0, 2.3, 0), Vector3(3, 0.3, 3), 300.0)
	var post := put(Vector3(0, 3.0, -1.2), Vector3(0.4, 1.2, 0.4), 30.0)
	await wait(0.5)
	c.bonds.bond(raft, post)
	var beam := put(Vector3(0, 2.6, -0.3), Vector3(2.5, 0.3, 0.3), 30.0) # lying on the raft, in front of the post
	await stand(Vector3(0, 2.6, 0.9))
	check(await grab_at(beam.global_position), "grab a beam lying on your raft")
	var raft_at := c.bonds.body_of(raft).global_position
	var reach := hand.hold_distance
	for i in 20: # ease it forward until it just touches the post: 0.55 m away
		hand.hold_distance = reach + 0.55 * (i + 1) / 20.0
		await wait(0.05)
	await wait(2.0)
	check(hand.is_holding(), "a beam held against your own raft's post for 2 s is kept")
	check(c.bonds.body_of(raft).global_position.distance_to(raft_at) < 0.1, "and the raft has not been moved")
	var fastest := [0.0]
	hand.hold_distance = reach + 2.0
	check(await until(0.5, func() -> bool:
		fastest[0] = maxf(fastest[0], c.bonds.body_of(raft).linear_velocity.length())
		return not hand.is_holding()), "shoving your raft along with it lets go within 0.5 s (%s, raft up to %.2f m/s)" % [hand.last_why, fastest[0]])
	await clear()

	print("a lever")
	put(Vector3(-4.4, 2.5, 1), Vector3(1, 1, 1))
	put(Vector3(-1.6, 2.5, 1), Vector3(1, 1, 1))
	raft = put(Vector3(-3, 3.15, 1), Vector3(3.8, 0.3, 3), 300.0)
	beam = put(Vector3(-3, 2.25, 3.6), Vector3(0.3, 0.3, 1.6), 30.0)
	await wait(1.0)
	await stand(Vector3(-3, 3.4, 1.4))
	check(await grab_at(beam.global_position), "standing on a raft on two crates, hold a beam lying beside it")
	hand.hold_distance = 2.4
	await turn_to(Vector3(-3, 2.4, 2.9), 1.0) # down beside the raft
	await turn_to(Vector3(-3, 2.4, 1.0), 1.0) # under it, between the crates
	var held_at := beam.global_position
	await turn_to(Vector3(-3, 3.6, 1.0), 1.0) # and up through it
	check(await until(1.5, func() -> bool: return not hand.is_holding()),
		"levering up the raft you stand on lets go (%s, raft y %.2f, beam was at %s)" % [hand.last_why, raft.global_position.y, held_at])
	await clear()

	print("odds and ends")
	crate = put(Vector3(0, 2.6, -3), Vector3(1, 1, 1), 20.0)
	await stand(Vector3(0, 2.1, 0))
	check(await grab_at(crate.global_position), "hold a crate")
	crate.queue_free()
	await step(3)
	check(not hand.is_holding(), "freed in the hand: let go")
	crate = put(Vector3(0, 2.6, -3), Vector3(1, 1, 1), 20.0)
	await wait(0.3)
	check(await grab_at(crate.global_position), "hold another")
	p.look_at_point(crate.global_position + Vector3(0, 1, -5))
	hand.throw()
	await step(2)
	check(not hand.is_holding() and crate.linear_velocity.length() > 12.0, "throw: 14 m/s (%.1f)" % crate.linear_velocity.length())
