# tests/run.sh interaction
# Cohesive DK Bananza interaction router: input map, dig/spray/grab/rip, BotW pickup, hand slots, bucket, climb, prompts.
extends TestLib

var c: CityWorld
var p: Player


func _run() -> void:
	print("input map")
	for a: StringName in [&"primary", &"secondary", &"grab_rip", &"interact", &"detach", &"drop_slot",
			&"rotate_hold", &"inventory_toggle", &"scroll_up", &"scroll_down", &"slot_1", &"slot_2"]:
		check(InputMap.has_action(a), "input map has %s" % a)
	for old: StringName in [&"pocket_detach", &"slot_3", &"slot_4", &"slot_5",
			&"hand_grab", &"hand_bond", &"use_tool", &"pocket", &"drop"]:
		check(not InputMap.has_action(old), "old action %s removed" % old)

	c = await city()
	p = player(c, Vector3(0, 2.1, 3))
	await wait(0.5)
	var hand: GameHand = p.hand
	var inv: Inventory = p.inventory
	var inter: Interaction = p.interaction
	check(inter != null and inv != null, "player has interaction and inventory nodes")
	if inter == null or inv == null:
		return

	print("free hands: dig, spray, cycle material")
	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 3.0, 3.0)), Vector3(0.8, 1.0, 1.0), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(-3.0, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	var pieces_before := c.debris.piece_count()
	inter.handle_action(&"primary", true)
	await step(3)
	inter.handle_action(&"primary", false)
	check(c.debris.piece_count() > pieces_before, "primary digs terrain and spawns debris (%d -> %d)" % [pieces_before, c.debris.piece_count()])
	check(inter.tear_progress == 0.0, "primary does not ramp tear_progress")

	inv.add_piece(Mat.TIMBER, 2)
	inv.add_piece(Mat.CONCRETE, 2)
	inv.select_material(Mat.TIMBER)
	inter.handle_action(&"scroll_down", true)
	check(inv.selected_material == Mat.CONCRETE, "scroll_down cycles pouch material forward")
	inter.handle_action(&"scroll_up", true)
	check(inv.selected_material == Mat.TIMBER, "scroll_up cycles pouch material backward")
	var pouch_before := inv.pouch_total()
	inter.handle_action(&"secondary", true)
	await step(2)
	inter.handle_action(&"secondary", false)
	check(inv.pouch_total() == pouch_before - 1, "secondary sprays from pouch (%d -> %d)" % [pouch_before, inv.pouch_total()])
	inv.drop_all(Vector3(0, 20, 0))
	for d in c.debris.get_children():
		d.queue_free()
	await step(2)

	print("free hands: BotW debris pickup + full pouch guard")
	p.look_at_point(Vector3(0, 3.0, 6.0))
	await step(2)
	var shard1 := c.debris.spawn_piece(p.camera.global_position - p.camera.global_basis.z * 2.0, Mat.TIMBER)
	shard1.freeze = true
	await step(2)
	inter.refresh_aim()
	var pr: Array[Dictionary] = inter.prompts()
	check(pr.size() >= 1 and pr[0].key == "E" and pr[0].label == "Pick up Timber", "aimed debris prompts E Pick up Timber (%s)" % [pr])
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check(inv.pouch.get(Mat.TIMBER, 0) == 1 and (not is_instance_valid(shard1) or shard1.is_queued_for_deletion()), "interact picks up aimed TerrainPiece into pouch and frees it")

	# Hold-to-scoop repeat every 0.08 s
	var shard2 := c.debris.spawn_piece(p.camera.global_position - p.camera.global_basis.z * 2.0 + Vector3(0, 0.25, 0), Mat.CONCRETE)
	var shard3 := c.debris.spawn_piece(p.camera.global_position - p.camera.global_basis.z * 2.0 + Vector3(0, -0.15, 0), Mat.STEEL)
	shard2.freeze = true
	shard3.freeze = true
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"interact", true)
	await wait(0.25)
	inter.handle_action(&"interact", false)
	await step(2)
	check(inv.pouch_total() == 3, "holding interact repeats BotW pickup every 0.08 s (total=%d)" % inv.pouch_total())

	# Review Focus #2: pouch at 120 leaves piece alive and does not block crate/device interact behind debris
	inv.add_piece(Mat.ROCK, Inventory.POUCH_CAPACITY - inv.pouch_total())
	check(inv.pouch_total() == Inventory.POUCH_CAPACITY, "pouch filled to capacity 120")
	var full_shard := c.debris.spawn_piece(p.camera.global_position - p.camera.global_basis.z * 2.0, Mat.TIMBER)
	full_shard.freeze = true
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check(is_instance_valid(full_shard) and not full_shard.is_queued_for_deletion() and inv.pouch_total() == Inventory.POUCH_CAPACITY, "when pouch is at 120, interact leaves TerrainPiece alive in world")

	var parts_before_full := c.parts.get_children()
	var blocked_crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	blocked_crate.set_meta(&"contents", &"fan")
	blocked_crate.freeze = true
	c.parts.add_child(blocked_crate)
	blocked_crate.global_position = p.camera.global_position - p.camera.global_basis.z * 2.6
	await step(2)
	inter.refresh_aim()
	pr = inter.prompts()
	check(pr.size() >= 1 and pr[0].key == "E" and pr[0].label == "Open", "full pouch hides debris prompt and shows E Open for crate behind debris (%s)" % [pr])
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check((not is_instance_valid(blocked_crate) or blocked_crate.is_queued_for_deletion()) and is_instance_valid(full_shard), "when pouch is at 120, interact opens crate behind debris while keeping piece alive")
	for child in c.parts.get_children():
		if not parts_before_full.has(child):
			child.queue_free()
	full_shard.queue_free()
	inv.drop_all(Vector3(0, 20, 0))
	for d in c.debris.get_children():
		d.queue_free()
	await step(2)

	print("free hands: crate interact and grab_rip")
	var parts_before := c.parts.get_children()
	var crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	crate.set_meta(&"contents", &"fan")
	crate.freeze = true
	c.parts.add_child(crate)
	crate.global_position = p.camera.global_position - p.camera.global_basis.z * 2.0
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check(not is_instance_valid(crate) or crate.is_queued_for_deletion(), "interact opens aimed crate")
	for child in c.parts.get_children():
		if not parts_before.has(child):
			child.queue_free()
	await step(2)

	var ng := box(Vector3(0, 3.0, 0), 20.0, Vector3.ONE)
	ng.freeze = true
	ng.set_meta(&"tk_no_grab", true)
	p.look_at_point(ng.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	await step(6)
	check(not hand.is_holding() and inter.tear_progress == 0.0, "tk_no_grab box is neither grabbed nor torn by grab_rip")
	inter.handle_action(&"grab_rip", false)
	ng.queue_free()
	await step(2)

	print("grab_rip + hand slot binding lifecycle")
	var fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	fan.freeze = true
	c.parts.add_child(fan)
	fan.global_position = Vector3(0, 3.0, 0.5)
	p.look_at_point(fan.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding() and hand.get_held() == fan, "grab_rip grabs aimed loose device into GameHand")
	inter.handle_action(&"slot_2", true)
	check(not hand.is_holding() and inv.active_hand == 1 and inv.hand_slots[0] == fan, "slot_2 stows held device in hand_slots[0] and frees GameHand")
	inter.handle_action(&"slot_1", true)
	check(hand.is_holding() and hand.get_held() == fan and inv.active_hand == 0 and inv.hand_slots[0] == null, "slot_1 brings stowed device back into GameHand")
	inter.handle_action(&"primary", true)
	inter.handle_action(&"primary", false)
	check(not hand.is_holding() and inv.hand_slots[0] == null, "primary while holding releases device and clears hand_slots[0]")
	p.look_at_point(fan.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	inter.handle_action(&"primary", false)
	check(hand.is_holding() and hand.get_held() == fan, "primary on an aimed part grabs it instead of digging")
	fan.queue_free()
	await step(2)

	# drop_slot while free-handed drops stowed hand slot item
	var spring_dev: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
	c.parts.add_child(spring_dev)
	inv.stow_item(spring_dev, &"hand", 0)
	check(inv.hand_slots[0] == spring_dev and not spring_dev.is_inside_tree(), "spring stowed in hand_slots[0]")
	inter.handle_action(&"drop_slot", true)
	check(inv.hand_slots[0] == null and spring_dev.is_inside_tree(), "drop_slot drops stowed active hand slot into world")
	spring_dev.queue_free()
	await step(2)

	print("grab_rip terrain chunk-rip straight into GameHand")
	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 3.0, 3.0)), Vector3(0.8, 1.0, 1.0), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(-3.0, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	await step(5)
	check(inter.tear_progress > 0.0 and inter.tear_progress <= 1.0, "holding grab_rip on near timber ramps tear_progress (%.2f)" % inter.tear_progress)
	inter.handle_action(&"grab_rip", false)
	await step(2)
	check(inter.tear_progress == 0.0, "releasing grab_rip resets tear_progress")

	c.world.build_box(Transform3D(Basis(), Vector3(6.5, 3.0, 3.0)), Vector3(0.5, 1.5, 1.5), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(6.5, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	await step(6)
	check(inter.tear_progress == 0.0, "terrain beyond 4m does not tear on grab_rip")
	inter.handle_action(&"grab_rip", false)

	c.world.build_box(Transform3D(Basis(), Vector3(-3.0, 3.0, 3.0)), Vector3(0.8, 1.0, 1.0), Mat.TIMBER, true)
	await settle(c.world)
	p.look_at_point(Vector3(-3.0, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	var ripped := await until(1.0, func() -> bool:
		inter.refresh_aim()
		return hand.is_holding())
	inter.handle_action(&"grab_rip", false)
	var ripped_part := hand.get_held()
	check(ripped and ripped_part != null and c.bridge.fragment_of(ripped_part) != null, "holding grab_rip on timber rips a slab straight into GameHand")
	if ripped_part:
		hand.release()
		ripped_part.queue_free()
	await step(2)

	print("Review Focus #3: unpocketable slot-stow refusal")
	var core: TowerCore = load("res://game/core/tower_core.tscn").instantiate()
	core.city = c
	c.parts.add_child(core)
	core.global_position = Vector3(0, 2.7, 0.5)
	p.look_at_point(core.global_position)
	await step(3)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding() and hand.get_held() == core, "grab_rip grabs TowerCore while on anchored footing")
	inter.handle_action(&"slot_2", true)
	check(hand.is_holding() and hand.get_held() == core and is_instance_valid(core) and inv.hand_slots[0] == null and inv.hand_slots[1] == null,
		"pressing slot_2 while holding TowerCore refuses stow and keeps holding it")
	hand.release()
	core.queue_free()
	await step(2)

	c.world.build_box(Transform3D(Basis(), Vector3(4.0, 3.0, 4.0)), Vector3(1.0, 1.0, 1.0), Mat.TIMBER, true)
	await settle(c.world)
	var big_slab := c.bridge.tear_box(Transform3D(Basis(), Vector3(4.0, 3.0, 4.0)), Vector3(0.5, 0.5, 0.5), 250)
	if big_slab:
		big_slab.gravity_scale = 0.0
		big_slab.global_position = Vector3(0, 3.0, 0.5)
		p.look_at_point(big_slab.global_position)
		await step(2)
		inter.refresh_aim()
		inter.handle_action(&"grab_rip", true)
		inter.handle_action(&"grab_rip", false)
		check(hand.is_holding() and hand.get_held() == big_slab, "grab_rip grabs > 1.25 m3 slab")
		inter.handle_action(&"slot_2", true)
		check(hand.is_holding() and hand.get_held() == big_slab and is_instance_valid(big_slab) and inv.hand_slots[0] == null,
			"pressing slot_2 while holding > 1.25 m3 slab refuses stow and keeps holding it")
		hand.release()
		big_slab.queue_free()
		await step(2)

	print("Bucket via E (fill and splash)")
	var bucket: Bucket = load("res://game/items/bucket.tscn").instantiate()
	_root.add_child(bucket)
	bucket.gravity_scale = 0.0
	p.global_position = Vector3(10.0, 0.5, 0.0)
	p.velocity = Vector3.ZERO
	bucket.global_position = Vector3(11.8, 0.2, 0.0)
	p.look_at_point(bucket.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding() and hand.get_held() == bucket, "grab_rip grabs Bucket")
	p.look_at_point(Vector3(12.5, -1.5, 0.0))
	await step(2)
	pr = inter.prompts()
	check(pr.size() >= 1 and pr[0].key == "E" and pr[0].label == "Fill", "holding empty Bucket near flood prompts E Fill (%s)" % [pr])
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	check(bucket.full, "interact while holding empty Bucket near flood fills it")
	pr = inter.prompts()
	check(pr.size() >= 1 and pr[0].key == "E" and pr[0].label == "Splash", "holding full Bucket prompts E Splash (%s)" % [pr])
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	check(not bucket.full, "interact while holding full Bucket splashes and empties it")
	hand.release()
	bucket.queue_free()
	p.global_position = Vector3(0, 2.1, 3)
	p.velocity = Vector3.ZERO
	await step(4)

	print("holding: throw, push/pull, bond, detach, rotate")
	var tbox := box(Vector3(0, 3.0, 0.5), 10.0, Vector3.ONE)
	p.look_at_point(tbox.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding(), "grabbed throwable box")
	var d0 := hand.hold_distance
	inter.handle_action(&"scroll_up", true)
	check(is_equal_approx(hand.hold_distance, d0 + 0.5), "scroll_up pushes held object")
	inter.handle_action(&"scroll_down", true)
	check(is_equal_approx(hand.hold_distance, d0), "scroll_down pulls held object")
	inter.handle_action(&"secondary", true)
	inter.handle_action(&"secondary", false)
	check(not hand.is_holding() and tbox.linear_velocity.length() > 5.0, "secondary throws held box")
	tbox.queue_free()
	await step(2)

	var p1 := box(Vector3(-0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	var p2 := box(Vector3(0.6, 7.0, 0.5), 10.0, Vector3.ONE)
	p1.gravity_scale = 0.0
	p2.gravity_scale = 0.0
	p.look_at_point(p1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	await step(2)
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	check(not c.bonds.get_bonds(p1).is_empty(), "interact while holding bonds to nearby part")
	inter.handle_action(&"detach", true)
	check(c.bonds.get_bonds(p1).is_empty(), "detach (F) while holding bonded part unbonds it")
	hand.release()
	p1.queue_free()
	p2.queue_free()
	await step(2)

	var rbox := box(Vector3(0, 2.55, 0.5), 10.0, Vector3.ONE)
	p.look_at_point(rbox.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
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
	rbox.queue_free()
	await step(2)

	print("Review Focus #4: climbing integration")
	c.world.build_box(Transform3D(Basis(), Vector3(2.0, 5.0, -3.0)), Vector3(1.5, 3.0, 1.0), Mat.CONCRETE, true)
	await settle(c.world)
	p.global_position = Vector3(2.0, 2.1, -0.5)
	p.velocity = Vector3.ZERO
	p.rotation = Vector3.ZERO
	p.camera.rotation = Vector3.ZERO
	await step(4)
	p.intent = {"move": Vector2(0, -1), "jump": false}
	check(await until(1.5, func() -> bool: return p.state == Player.CLIMB), "player auto-latches onto climbable wall")
	p.intent = {"move": Vector2.ZERO, "jump": false}
	await step(2)
	p.look_at_point(Vector3(2.0, p.camera.global_position.y, -3.0))
	await step(2)
	inter.refresh_aim()

	# slot_1/slot_2 during CLIMB switches active_hand without pulling stowed item into GameHand
	var climb_fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	c.parts.add_child(climb_fan)
	check(inv.stow_item(climb_fan, &"hand", 1), "stowed fan in hand_slots[1] before climb slot switch")
	inter.handle_action(&"slot_2", true)
	check(inv.active_hand == 1 and not hand.is_holding() and inv.hand_slots[1] == climb_fan,
		"slot_2 during CLIMB switches active_hand without pulling stowed item into GameHand")
	inter.handle_action(&"slot_1", true)
	check(inv.active_hand == 0 and not hand.is_holding() and inv.hand_slots[1] == climb_fan,
		"slot_1 during CLIMB switches active_hand back without pulling item")
	var taken_climb_fan := inv.take_slot(&"hand", 1)
	if is_instance_valid(taken_climb_fan):
		taken_climb_fan.queue_free()

	# grab_rip blocked while climbing
	var climb_box := box(Vector3(2.0, p.camera.global_position.y, -1.0), 5.0, Vector3(0.5, 0.5, 0.5))
	climb_box.gravity_scale = 0.0
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	await step(3)
	check(not hand.is_holding() and inter.tear_progress == 0.0, "grab_rip is blocked while CLIMB")
	inter.handle_action(&"grab_rip", false)
	climb_box.queue_free()
	await step(2)

	# interact pickup works while climbing
	var climb_shard := c.debris.spawn_piece(p.camera.global_position - p.camera.global_basis.z * 1.0, Mat.CONCRETE)
	climb_shard.freeze = true
	await step(2)
	inter.refresh_aim()
	var climb_pouch := inv.pouch_total()
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check(inv.pouch_total() == climb_pouch + 1 and (not is_instance_valid(climb_shard) or climb_shard.is_queued_for_deletion()), "interact pickup works while CLIMB")

	# secondary spray works while climbing (aim along wall > Sprayer.SELF_GUARD 1.3m)
	p.look_at_point(Vector3(2.0, p.global_position.y + 4.0, -3.0))
	await step(2)
	inter.refresh_aim()
	pouch_before = inv.pouch_total()
	inter.handle_action(&"secondary", true)
	await step(2)
	inter.handle_action(&"secondary", false)
	check(inv.pouch_total() == pouch_before - 1, "secondary spray works while CLIMB")

	# primary dig works while climbing and drops climber to WALK when wall is carved away
	p.look_at_point(Vector3(2.0, p.global_position.y + Player.CHEST, -3.0))
	await step(2)
	inter.refresh_aim()
	pieces_before = c.debris.piece_count()
	inter.handle_action(&"primary", true)
	var dropped_walk := await until(1.5, func() -> bool: return p.state == Player.WALK)
	inter.handle_action(&"primary", false)
	check(c.debris.piece_count() > pieces_before, "primary dig works while CLIMB")
	check(dropped_walk, "digging away the climbed wall drops player to WALK")
	p.global_position = Vector3(0, 2.1, 3)
	p.velocity = Vector3.ZERO
	inv.drop_all(Vector3(0, 20, 0))
	for d in c.debris.get_children():
		d.queue_free()
	await step(4)

	print("inventory_toggle")
	var toggle_events: Array[bool] = []
	inter.inventory_toggled.connect(func(open: bool) -> void: toggle_events.append(open))
	check(not inter.inventory_open, "inventory starts closed")
	inter.handle_action(&"inventory_toggle", true)
	check(inter.inventory_open and toggle_events == [true], "inventory_toggle opens inventory and emits signal")
	# World input blocked while inventory_open
	pieces_before = c.debris.piece_count()
	p.look_at_point(Vector3(-3.0, 3.0, 3.0))
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"primary", true)
	await step(2)
	inter.handle_action(&"primary", false)
	check(c.debris.piece_count() == pieces_before, "primary blocked while inventory_open")
	inter.handle_action(&"inventory_toggle", true)
	check(not inter.inventory_open and toggle_events == [true, false], "inventory_toggle closes inventory")

	# Esc (ui_cancel) closes inventory_open and outside clicks do not recapture mouse while open
	p.is_local = true
	inter.handle_action(&"inventory_toggle", true)
	check(inter.inventory_open, "inventory reopened for ui_cancel check")
	var click_ev := InputEventMouseButton.new()
	click_ev.button_index = MOUSE_BUTTON_LEFT
	click_ev.pressed = true
	p._unhandled_input(click_ev)
	check(inter.inventory_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "outside click while inventory_open does not recapture mouse or close inventory")
	var cancel_ev := InputEventAction.new()
	cancel_ev.action = &"ui_cancel"
	cancel_ev.pressed = true
	inter._unhandled_input(cancel_ev)
	check(not inter.inventory_open, "ui_cancel in Interaction._unhandled_input closes inventory_open")
	inter.handle_action(&"inventory_toggle", true)
	check(inter.inventory_open, "inventory reopened for Player ui_cancel check")
	p._unhandled_input(cancel_ev)
	check(not inter.inventory_open, "ui_cancel in Player._unhandled_input closes inventory_open")
	p.is_local = false

	# Opening inventory auto-stows held pocketable item into hand_slots so it can move to pack_slots;
	# grabbing while active_hand is occupied falls back to 1 - active_hand
	var held_fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	held_fan.freeze = true
	c.parts.add_child(held_fan)
	held_fan.global_position = Vector3(0, 3.0, 0.5)
	p.look_at_point(held_fan.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding() and inter.held_hand_slot() == 0 and inter.held_hand_item() == held_fan,
		"held pocketable fan binds to active_hand 0")
	inter.handle_action(&"inventory_toggle", true)
	check(inter.inventory_open and not hand.is_holding() and inter.held_hand_slot() == -1 and inv.hand_slots[0] == held_fan,
		"opening inventory auto-stows held item into hand_slots[0] and releases GameHand")
	check(inv.move_item(&"hand", 0, &"pack", 0) and inv.hand_slots[0] == null and inv.pack_slots[0] == held_fan,
		"auto-stowed item moves cleanly from hand_slots[0] to pack_slots[0]")
	inter.handle_action(&"inventory_toggle", true)
	var taken_pack_fan := inv.take_slot(&"pack", 0)
	if is_instance_valid(taken_pack_fan):
		taken_pack_fan.queue_free()
	var slot0_spring: RigidBody3D = DeviceTable.scene(&"spring").instantiate()
	c.parts.add_child(slot0_spring)
	inv.stow_item(slot0_spring, &"hand", 0)
	inv.select_hand(0)
	var held_fan2: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	held_fan2.freeze = true
	c.parts.add_child(held_fan2)
	held_fan2.global_position = Vector3(0, 3.0, 0.5)
	p.look_at_point(held_fan2.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	check(hand.is_holding() and inter.held_hand_slot() == 1 and inv.active_hand == 1,
		"grabbing pocketable item when active_hand occupied falls back to 1 - active_hand")
	hand.release()
	held_fan2.queue_free()
	var taken_spring0 := inv.take_slot(&"hand", 0)
	if is_instance_valid(taken_spring0):
		taken_spring0.queue_free()
	inv.select_hand(0)
	await step(2)

	print("prompts and highlight")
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
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Open" and pr[1].key == "LMB" and pr[1].label == "Grab", "crate prompt is E Open + LMB Grab (%s)" % [pr])
	pcrate.queue_free()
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
	check(pr.size() == 2 and pr[0].label == "Turn On" and pr[1].key == "LMB" and pr[1].label == "Grab", "inactive fan prompts: Turn On + LMB Grab (%s)" % [pr])
	fdev.active = true
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Turn Off" and pr[1].key == "LMB" and pr[1].label == "Grab", "active fan prompts: Turn Off + LMB Grab (%s)" % [pr])
	fdev.durability = 10.0
	fdev.wear = 10.0
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "LMB" and pr[0].label == "Grab", "burned-out fan hides Turn On, shows LMB Grab (%s)" % [pr])
	pfan.queue_free()
	await step(2)

	# Holding prompts: glue, detach, rotate, immovable, anchor
	var b1 := box(Vector3(-0.6, 11.0, 6.0), 10.0, Vector3.ONE)
	var b2 := box(Vector3(0.6, 11.0, 6.0), 10.0, Vector3.ONE)
	var b3 := box(Vector3(-1.8, 11.0, 6.0), 10.0, Vector3.ONE)
	b1.gravity_scale = 0.0
	b2.gravity_scale = 0.0
	b3.gravity_scale = 0.0
	c.bonds.bond(b1, b3)
	await step(2)
	p.look_at_point(b1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Glue" and pr[0].accent == &"glue" and pr[1].key == "F" and pr[1].label == "Detach", "holding bonded near glue: E Glue (green) + F Detach (%s)" % [pr])
	hand.immovable = true
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "F" and pr[0].label == "Detach", "immovable bonded build hides Glue and Rotate, keeps Detach (%s)" % [pr])
	hand.immovable = false
	inter.set_rotating(true)
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "WASD" and pr[0].label == "Rotate", "rotate mode shows single WASD Rotate pill (%s)" % [pr])
	inter.set_rotating(false)
	b2.queue_free()
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].label == "Detach" and pr[1].label == "Rotate", "holding bonded without glue candidate: Detach + Rotate (%s)" % [pr])
	hand.release()
	b1.queue_free()
	b3.queue_free()
	await step(2)

	p.global_position = Vector3(0, 2.1, 3)
	p.velocity = Vector3.ZERO
	var anc := StaticBody3D.new()
	var acs := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = Vector3.ONE
	acs.shape = ash
	anc.add_child(acs)
	anc.set_meta(&"tk_anchor", true)
	anc.position = Vector3(0.55, 7.0, 0.5)
	_root.add_child(anc)
	var a1 := box(Vector3(-0.55, 7.0, 0.5), 10.0, Vector3.ONE)
	a1.gravity_scale = 0.0
	p.look_at_point(a1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 2 and pr[0].key == "E" and pr[0].label == "Anchor" and pr[0].accent == &"glue" and pr[1].label == "Rotate", "holding near tk_anchor: E Anchor (green) + R Rotate (%s)" % [pr])
	inter.handle_action(&"interact", true)
	inter.handle_action(&"interact", false)
	await step(2)
	check(a1.freeze and not hand.is_holding(), "anchoring freezes part and releases hand")
	p.look_at_point(a1.global_position)
	await step(2)
	inter.refresh_aim()
	inter.handle_action(&"grab_rip", true)
	inter.handle_action(&"grab_rip", false)
	await step(2)
	pr = inter.prompts()
	check(pr.size() == 1 and pr[0].key == "F" and pr[0].label == "Detach", "re-grabbed anchored part prompts F Detach (%s)" % [pr])
	inter.handle_action(&"detach", true)
	await step(2)
	check(not a1.freeze, "pressing F detaches standalone anchored part")
	hand.release()
	a1.queue_free()
	anc.queue_free()
	await step(2)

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
