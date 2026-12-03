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

	print("prompts")
	p.active = false
	check(inter.prompts().is_empty(), "inactive player has no prompts")
	p.active = true
	p.state = Player.DOWN
	check(inter.prompts().is_empty(), "DOWN player has no prompts")
	p.state = Player.WALK

	p.look_at_point(Vector3(0, 20.0, 3.0))
	await step(2)
	inter.refresh_aim()
	check(inter.prompts().is_empty(), "aiming at open sky shows no prompts")

	var pcrate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	pcrate.freeze = true
	_root.add_child(pcrate)
	pcrate.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(pcrate.global_position)
	await step(2)
	inter.refresh_aim()
	var pr: Array[Dictionary] = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Open" and pr[1].key == "LMB" and pr[1].label == "Grab", "crate prompt is E Open + LMB Grab (%s)" % [pr])
	pcrate.queue_free()
	await step(2)

	var bp_item: RigidBody3D = load("res://game/items/backpack_item.tscn").instantiate()
	bp_item.freeze = true
	_root.add_child(bp_item)
	bp_item.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(bp_item.global_position)
	await step(2)
	inter.refresh_aim()
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Equip" and pr[1].key == "LMB" and pr[1].label == "Grab", "backpack prompt is E Equip + LMB Grab (%s)" % [pr])
	bp_item.queue_free()
	await step(2)

	var pfan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	pfan.freeze = true
	_root.add_child(pfan)
	pfan.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	var fdev: TkDevice = DeviceTable.device(pfan)
	fdev.active = false
	p.look_at_point(pfan.global_position)
	await step(2)
	inter.refresh_aim()
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn On" and pr[1].key == "F" and pr[1].label == "Pocket", "inactive fan prompts: Turn On + Pocket (%s)" % [pr])
	fdev.active = true
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn Off" and pr[1].label == "Pocket", "active fan prompts: Turn Off + Pocket (%s)" % [pr])
	fdev.durability = 10.0
	fdev.wear = 10.0
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Pocket" and pr[1].key == "LMB" and pr[1].label == "Grab", "burned-out fan hides Turn On, shows Pocket + Grab (%s)" % [pr])
	fdev.wear = 0.0
	fdev.active = false

	# Full slots hides Pocket, falls back to LMB Grab
	var fill1: Bucket = load("res://game/items/bucket.tscn").instantiate()
	var fill2: Bucket = load("res://game/items/bucket.tscn").instantiate()
	_root.add_child(fill1)
	_root.add_child(fill2)
	pack.add(fill1)
	pack.add(fill2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn On" and pr[1].key == "LMB" and pr[1].label == "Grab", "full slots hides Pocket, shows Turn On + Grab (%s)" % [pr])

	# Bucket Fill / Splash + max-2 cap
	pack.select_slot(0)
	fill1.full = true
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn On" and pr[1].key == "LMB" and pr[1].label == "Grab", "aimed grabbable takes 2nd slot before bucket Splash (%s)" % [pr])
	pack.take(1).queue_free()
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn On" and pr[1].label == "Pocket", "fan + pocket + full bucket strictly caps at 2 pills (%s)" % [pr])
	pfan.queue_free()
	await step(2)

	p.global_position = Vector3(10.0, 0.5, 0.0)
	p.look_at_point(Vector3(12.5, -1.5, 0.0))
	fill1.full = false
	await step(2)
	inter.refresh_aim()
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "RMB" and pr[0].label == "Fill", "empty bucket over flood prompts RMB Fill (%s)" % [pr])
	fill1.full = true
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "RMB" and pr[0].label == "Splash", "full bucket prompts RMB Splash (%s)" % [pr])
	pack.take(0).queue_free()
	p.global_position = Vector3(0, 2.1, 3)
	p.velocity = Vector3.ZERO
	await step(4)

	# Holding prompts: unbonded pocketable, bonded small, glue, anchor, rotate mode, immovable
	var pbuck: Bucket = load("res://game/items/bucket.tscn").instantiate()
	_root.add_child(pbuck)
	pbuck.gravity_scale = 0.0
	pbuck.global_position = Vector3(0, 7.0, 0.5)
	p.look_at_point(pbuck.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Pocket" and pr[1].label == "Rotate", "holding unbonded pocketable: Pocket + Rotate (%s)" % [pr])

	inter.set_rotating(true)
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "WASD" and pr[0].label == "Rotate", "rotate mode shows single WASD Rotate pill (%s)" % [pr])
	inter.set_rotating(false)
	hand.release()
	pbuck.queue_free()
	await step(2)

	var b1 := box(Vector3(-0.6, 9.0, 0.5), 10.0, Vector3.ONE)
	var b2 := box(Vector3(0.6, 9.0, 0.5), 10.0, Vector3.ONE)
	var b3 := box(Vector3(-1.8, 9.0, 0.5), 10.0, Vector3.ONE)
	b1.gravity_scale = 0.0
	b2.gravity_scale = 0.0
	b3.gravity_scale = 0.0
	c.bonds.bond(b1, b3)
	await step(2)
	p.look_at_point(b1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Glue" and pr[0].accent == &"glue" and pr[1].key == "F" and pr[1].label == "Detach", "holding bonded near glue: E Glue (green) + F Detach (%s)" % [pr])
	hand.immovable = true
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "F" and pr[0].label == "Detach", "immovable bonded build hides Glue and Rotate, keeps Detach (%s)" % [pr])
	hand.immovable = false
	b2.queue_free()
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Detach" and pr[1].label == "Rotate", "holding bonded without glue candidate: Detach + Rotate (%s)" % [pr])
	hand.release()
	b1.queue_free()
	b3.queue_free()
	await step(2)

	var anc := StaticBody3D.new()
	var acs := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = Vector3.ONE
	acs.shape = ash
	anc.add_child(acs)
	anc.set_meta(&"tk_anchor", true)
	anc.position = Vector3(0.6, 7.0, 0.5)
	_root.add_child(anc)
	var a1 := box(Vector3(-0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	a1.gravity_scale = 0.0
	p.look_at_point(a1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Anchor" and pr[0].accent == &"glue" and pr[1].label == "Rotate", "holding near tk_anchor: E Anchor (green) + R Rotate (%s)" % [pr])
	hand.release()
	a1.queue_free()
	anc.queue_free()
	await step(2)

	print("review fixes: anchored detach, non-fragment RMB, uncaptured mouse")
	# 1. Standalone anchored part shows F Detach and un-anchors on F
	var anc2 := StaticBody3D.new()
	var acs2 := CollisionShape3D.new()
	var ash2 := BoxShape3D.new()
	ash2.size = Vector3.ONE
	acs2.shape = ash2
	anc2.add_child(acs2)
	anc2.set_meta(&"tk_anchor", true)
	anc2.position = Vector3(0.6, 7.0, 0.5)
	_root.add_child(anc2)
	var a2 := box(Vector3(-0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	a2.gravity_scale = 0.0
	p.look_at_point(a2.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	inter.handle_action(&"interact", true)
	await step(2)
	check(a2.freeze, "standalone part is anchored (freeze=true)")
	check(not hand.is_holding(), "anchoring releases the hand immediately")
	p.look_at_point(a2.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "F" and pr[0].label == "Detach", "re-grabbed anchored part prompts F Detach (%s)" % [pr])
	inter.handle_action(&"pocket_detach", true)
	await step(2)
	check(not a2.freeze, "pressing F detaches standalone anchored part")
	hand.release()
	a2.queue_free()
	anc2.queue_free()
	await step(2)

	# 2. Holding RMB on non-fragment RigidBody3D (crate) does not ramp tear_progress
	var nf_crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	nf_crate.freeze = true
	_root.add_child(nf_crate)
	nf_crate.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(nf_crate.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"secondary", true)
	await step(6)
	check(inter.tear_progress == 0.0, "holding secondary on non-fragment crate does not ramp tear_progress (%.2f)" % inter.tear_progress)
	inter.handle_action(&"secondary", false)
	nf_crate.queue_free()
	await step(2)

	# 3. Uncaptured mouse while local clears held rotate_hold and tear holds
	var rbox := box(Vector3(0, 7.0, 0.5), 10.0, Vector3.ONE)
	rbox.gravity_scale = 0.0
	p.look_at_point(rbox.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	inter.handle_action(&"rotate_hold", true)
	check(inter.is_rotating(), "rotate_hold active before mouse uncapture")
	p.is_local = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await step(2)
	check(not inter.is_rotating(), "uncaptured mouse clears stuck rotate_hold")
	p.is_local = false
	hand.release()
	rbox.queue_free()
	await step(2)

	print("selection outline highlight")
	var hcrate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	hcrate.freeze = true
	_root.add_child(hcrate)
	hcrate.global_position = p.camera.global_position + Vector3(0, 0, -5.0)
	var hmesh := hcrate.find_children("*", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	p.look_at_point(hcrate.global_position)
	await step(3)
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "LMB" and pr[0].label == "Grab", "distant grabbable crate shows LMB Grab (%s)" % [pr])
	check(hmesh.material_overlay == Interaction.SELECTED, "aimed selectable item gets bright outline overlay")
	p.look_at_point(Vector3(0, 20.0, 3.0))
	await step(3)
	check(hmesh.material_overlay == null, "looking away clears outline overlay")
	hcrate.queue_free()
	await step(2)
