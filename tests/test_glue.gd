# tests/run.sh glue
# Two items side by side on the foundation glue to each other, not to the ground they stand on: tk_build's
# find_bond() filled its result cap with the world's chunk shapes and fell back to the anchor, so nothing could
# ever be glued to anything resting on the ground.
extends TestLib

const BUCKET := preload("res://game/items/bucket.tscn")

var c: CityWorld
var p: Player
var hand: GameHand


func item(at: Vector3) -> RigidBody3D:
	var n: RigidBody3D = BUCKET.instantiate()
	n.add_to_group(&"kept")
	_root.add_child(n)
	n.global_position = at
	return n


func _run() -> void:
	c = await city()
	p = player(c, Vector3(0, 3.0, -3.6))
	hand = p.hand

	# Nothing but the ground in reach: the foundation is the anchor.
	var lone := item(Vector3(0, 4.0, 0))
	await step(20)
	var ground := c.bonds.find_bond(lone, hand.bond_distance, lone)
	check(not ground.is_empty() and ground.get("anchor", false), "alone over the ground, the anchor is the ground (%s)" % [ground.get("other")])
	lone.queue_free()
	await step(2)

	var a := item(Vector3(-2.0, 2.23, 0.5))
	var b := item(Vector3(-1.45, 2.23, 0.5))
	await step(30)
	var cand := c.bonds.find_bond(a, hand.bond_distance, a)
	check(not cand.is_empty() and cand.get("other") == b and not cand.get("anchor", false),
		"the item beside it is the bond, not the ground (%s)" % [cand.get("other")])

	p.look_at_point(a.global_position)
	await step(2)
	check(hand.grab(), "the hand grabs one (%s)" % [hand.last_why])
	p.look_at_point(b.global_position)
	p.global_position = Vector3(0.4, 3.0, -3.0)
	await step(60)
	var near := hand.get_bond_candidate()
	check(not near.is_empty() and near.get("other") == b, "holding it beside the other, the glue is the other item (%s)" % [near.get("other")])
	check(hand.bond(), "the hand glues them")
	check(c.bonds.get_bonds(a).size() == 1 and c.bonds.get_bonds(b).size() == 1, "the two items are welded")
