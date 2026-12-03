# tests/run.sh interaction
# Modal interaction router: unified input map, mode dispatch, rotate mode, and reticle prompt rules.
extends TestLib

var c: CityWorld
var p: Player


func _run() -> void:
	print("input map")
	for a: StringName in [&"primary", &"secondary", &"interact", &"pocket_detach", &"drop_slot",
			&"rotate_hold", &"scroll_up", &"scroll_down", &"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5"]:
		check(InputMap.has_action(a), "input map has %s" % a)
	for old: StringName in [&"hand_grab", &"hand_bond", &"use_tool", &"pocket", &"drop"]:
		check(not InputMap.has_action(old), "old action %s removed" % old)

	c = await city()
	p = player(c, Vector3(0, 2.1, 3))
	await wait(0.5)
	var hand: GameHand = p.hand
	var pack: Backpack = p.backpack
	var inter: Interaction = p.interaction
	check(inter != null, "player has interaction node")
	if inter == null:
		return

	print("hands empty: grab vs no_grab")
	var b := box(Vector3(0, 3.0, 0), 20.0, Vector3.ONE)
	b.freeze = true
	p.look_at_point(b.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	check(hand.is_holding() and hand.get_held() == b, "primary grabs aimed grabbable box")
	inter.handle_action(&"primary", true)
	check(not hand.is_holding(), "primary releases held box")
	b.queue_free()
	await step(2)

	var ng := box(Vector3(0, 3.0, 0), 20.0, Vector3.ONE)
	ng.freeze = true
	ng.set_meta(&"tk_no_grab", true)
	p.look_at_point(ng.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(6)
	check(not hand.is_holding() and inter.tear_progress == 0.0, "tk_no_grab box is neither grabbed nor torn")
	inter.handle_action(&"primary", false)
	ng.queue_free()
	await step(2)

	print("hands empty: tear slab within reach vs beyond reach")
	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 3.0, 3.0)), Vector3(0.5, 1.0, 1.0), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(-3.0, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(5)
	check(inter.tear_progress > 0.0 and inter.tear_progress <= 1.0, "holding primary on near timber ramps tear_progress (%.2f)" % inter.tear_progress)
	inter.handle_action(&"primary", false)
	await step(2)
	check(inter.tear_progress == 0.0, "releasing primary resets tear_progress")

	c.world.build_box(Transform3D(Basis(), Vector3(6.5, 3.0, 3.0)), Vector3(0.5, 1.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(6.5, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(6)
	check(inter.tear_progress == 0.0, "terrain beyond 4m does not tear")
	inter.handle_action(&"primary", false)

	print("hands empty: slots, interact, pocket, bucket")
	inter.handle_action(&"scroll_down", true)
	check(pack.active == 1, "scroll_down advances slot")
	inter.handle_action(&"scroll_up", true)
	check(pack.active == 0, "scroll_up moves slot back")
	inter.handle_action(&"slot_2", true)
	check(pack.active == 1, "slot_2 selects index 1")
	inter.handle_action(&"slot_1", true)
	check(pack.active == 0, "slot_1 selects index 0")

	var parts_before := c.parts.get_children()
	var crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	crate.set_meta(&"contents", &"fan")
	crate.freeze = true
	c.parts.add_child(crate)
	crate.global_position = p.camera.global_position - p.camera.global_basis.z * 2.0
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"interact", true)
	await step(2)
	check(not is_instance_valid(crate) or crate.is_queued_for_deletion(), "interact opens aimed crate")
	for child in c.parts.get_children():
		if not parts_before.has(child):
			child.queue_free()
	await step(2)

	var bucket_p: Bucket = load("res://game/items/bucket.tscn").instantiate()
	bucket_p.freeze = true
	_root.add_child(bucket_p)
	bucket_p.global_position = p.camera.global_position - p.camera.global_basis.z * 2.0
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"pocket_detach", true)
	check(pack.count() == 1, "pocket_detach pockets aimed item")
	inter.handle_action(&"drop_slot", true)
	check(pack.count() == 0, "drop_slot takes out active slot")
	bucket_p.queue_free()
	await step(2)

	var bucket: Bucket = load("res://game/items/bucket.tscn").instantiate()
	_root.add_child(bucket)
	pack.add(bucket)
	pack.select_slot(0)
	p.global_position = Vector3(10.0, 0.5, 0.0)
	p.look_at_point(Vector3(12.5, -1.5, 0.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"secondary", true)
	check(bucket.full, "secondary with empty bucket fills from flood")
	inter.handle_action(&"secondary", true)
	check(not bucket.full, "secondary with full bucket splashes")
	pack.take(0).queue_free()
	p.global_position = Vector3(0, 2.1, 3)
	p.velocity = Vector3.ZERO
	await step(4)

	print("holding: throw, push/pull, bond, unbond, pocket, rotate")
	var tbox := box(Vector3(0, 3.0, 0.5), 10.0, Vector3.ONE)
	p.look_at_point(tbox.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	check(hand.is_holding(), "grabbed throwable box")
	var d0 := hand.hold_distance
	inter.handle_action(&"scroll_up", true)
	check(is_equal_approx(hand.hold_distance, d0 + 0.5), "scroll_up pushes held object")
	inter.handle_action(&"scroll_down", true)
	check(is_equal_approx(hand.hold_distance, d0), "scroll_down pulls held object")
	inter.handle_action(&"secondary", true)
	check(not hand.is_holding() and tbox.linear_velocity.length() > 5.0, "secondary throws held box")
	tbox.queue_free()
	await step(2)

	var k := box(Vector3(0, 2.55, 0.5), 1000.0, Vector3.ONE)
	k.set_meta(&"tk_unliftable", true)
	p.look_at_point(k.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	check(hand.is_holding(), "grabbed Core on anchored footing")
	inter.handle_action(&"secondary", true)
	check(not hand.is_holding() and k.linear_velocity.length() < 3.0, "secondary does not fling unliftable Core")
	k.queue_free()
	await step(2)

	var p1 := box(Vector3(-0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	var p2 := box(Vector3(0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	p1.gravity_scale = 0.0
	p2.gravity_scale = 0.0
	p.look_at_point(p1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	inter.handle_action(&"interact", true)
	check(not c.bonds.get_bonds(p1).is_empty(), "interact while holding bonds to nearby part")
	inter.handle_action(&"pocket_detach", true)
	check(c.bonds.get_bonds(p1).is_empty(), "pocket_detach while holding bonded part detaches it")
	hand.release()
	p1.queue_free()
	p2.queue_free()
	await step(2)

	var dev_box: Bucket = load("res://game/items/bucket.tscn").instantiate()
	_root.add_child(dev_box)
	dev_box.global_position = Vector3(0, 2.55, 0.5)
	p.look_at_point(dev_box.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	var rel0 := hand.hold_rel.basis
	inter.handle_action(&"rotate_hold", true)
	check(inter.is_rotating(), "holding rotate_hold enters rotate mode")
	inter.handle_action(&"move_left", true)
	check(not hand.hold_rel.basis.is_equal_approx(rel0), "move_left in rotate mode rotates held yaw")
	var rel1 := hand.hold_rel.basis
	inter.handle_action(&"move_forward", true)
	check(not hand.hold_rel.basis.is_equal_approx(rel1), "move_forward in rotate mode rotates held pitch")
	hand.release()
	check(not inter.is_rotating(), "releasing held object exits rotate mode immediately")
	inter.handle_action(&"rotate_hold", false)

	p.look_at_point(dev_box.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	inter.handle_action(&"pocket_detach", true)
	check(not hand.is_holding() and pack.count() == 1, "pocket_detach while holding unbonded pocketable pockets it")
	pack.take(0).queue_free()
	await step(2)
