# tests/run.sh hud
# Nintendo-style reticle prompt pills and radial tear progress ring.
extends TestLib


func _run() -> void:
	var c := await city()
	var p := player(c, Vector3(0, 2.1, 3))
	await wait(0.5)

	var hud: CanvasLayer = load("res://game/ui/hud.tscn").instantiate()
	hud.player = p
	_root.add_child(hud)
	await step(2)

	print("hud structure")
	check(hud.get_node_or_null(^"Hint") == null, "old plain-text Hint label removed")
	var prompts := hud.get_node_or_null(^"ReticlePrompts") as ReticlePrompts
	var ring := hud.get_node_or_null(^"TearRing") as TearRing
	var slots := hud.get_node_or_null(^"Slots") as HBoxContainer
	var pouch_label := hud.get_node_or_null(^"PouchLabel") as Label
	var inv_ui := hud.get_node_or_null(^"InventoryUI")
	check(prompts != null, "ReticlePrompts node present")
	check(ring != null, "TearRing node present")
	check(slots != null and slots.get_child_count() == 2, "Slots renders 2 Hand Slot labels")
	check(pouch_label != null, "PouchLabel node present")
	check(inv_ui != null and not inv_ui.visible, "InventoryUI node present and hidden by default")
	if prompts == null or ring == null:
		return

	print("reticle prompts")
	prompts.set_prompts([], false)
	check(prompts.visible_pill_count() == 0, "empty prompts shows 0 pills")
	var base_children: int = prompts.get_child_count()
	check(base_children == 2, "2 pooled pill nodes pre-allocated (%d)" % base_children)

	prompts.set_prompts([{"key": "E", "label": "Open", "accent": &""}], false)
	check(prompts.visible_pill_count() == 1 and prompts.pill_labels() == ["Open"], "single prompt renders 1 pill")
	var p0: PanelContainer = prompts.get_child(0)
	check(p0.get_node(^"Row/Keycap").visible and not p0.get_node(^"Row/Mouse").visible, "key E shows keycap badge, not mouse icon")
	check((p0.get_node(^"Row/Keycap/Key") as Label).text == "E", "keycap text is E")

	prompts.set_prompts([
		{"key": "E", "label": "Glue", "accent": &"glue"},
		{"key": "F", "label": "Detach", "accent": &""},
		{"key": "R", "label": "Rotate", "accent": &""},
	], true)
	check(prompts.visible_pill_count() == 2 and prompts.pill_labels() == ["Glue", "Detach"], "strictly caps at 2 pills even if 3 passed")
	check(prompts.get_child_count() == base_children, "no per-update child allocation")
	var glue_box := p0.get_theme_stylebox(&"panel") as StyleBoxFlat
	var p1: PanelContainer = prompts.get_child(1)
	var def_box := p1.get_theme_stylebox(&"panel") as StyleBoxFlat
	check(glue_box != null and def_box != null and glue_box != def_box and glue_box.border_color.g > 0.8, "glue accent uses emerald highlight style")
	check(p1.modulate.a < 1.0, "second pill is subtly dimmed (%.2f)" % p1.modulate.a)

	prompts.set_prompts([{"key": "RMB", "label": "Splash", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "RMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"RMB", "RMB mouse icon highlights right button")
	prompts.set_prompts([{"key": "LMB", "label": "Grab", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "LMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"LMB", "LMB mouse icon highlights left button")
	prompts.set_prompts([{"key": "MMB", "label": "Grab", "accent": &""}], false)
	check(p0.get_node(^"Row/Mouse").visible and not p0.get_node(^"Row/Keycap").visible, "MMB uses mouse icon instead of keycap label")
	check(p0.get_node(^"Row/Mouse").button == &"MMB", "MMB mouse icon highlights middle button")

	print("tear ring")
	ring.set_progress(0.0)
	check(not ring.visible, "tear ring hidden at 0.0")
	ring.set_progress(0.5)
	check(ring.visible and is_equal_approx(ring.progress, 0.5), "tear ring visible at 0.5")
	ring.set_progress(0.0)
	check(not ring.visible, "tear ring hides again at 0.0")

	print("live hud binding")
	var crate: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	crate.freeze = true
	_root.add_child(crate)
	crate.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(crate.global_position)
	await step(3)
	await process_frame
	check(prompts.visible_pill_count() == 2 and prompts.pill_labels() == ["Open", "Grab"], "HUD _process reflects aimed crate prompts (%s)" % [prompts.pill_labels()])
	crate.queue_free()
	await step(3)
	await process_frame
	check(prompts.visible_pill_count() == 0, "HUD clears prompt when target gone")

	print("pouch badge and inventory ui")
	p.inventory.add_piece(Mat.CONCRETE, 12)
	await process_frame
	check(pouch_label != null and "12/120" in pouch_label.text, "pouch badge reflects 12/120 after adding concrete (%s)" % [pouch_label.text if pouch_label else ""])

	p.interaction.handle_action(&"inventory_toggle", true)
	await process_frame
	check(inv_ui != null and inv_ui.visible, "inventory_toggle shows InventoryUI")
	p.interaction.handle_action(&"inventory_toggle", true)
	await process_frame
	check(inv_ui != null and not inv_ui.visible, "second inventory_toggle hides InventoryUI")

	var fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	c.parts.add_child(fan)
	check(p.inventory.stow_item(fan, &"hand", 0), "stows fan in hand_slots[0]")
	await process_frame
	check(slots != null and slots.get_child_count() == 2 and "fan" in (slots.get_child(0) as Label).text, "HUD bottom bar shows stowed fan in Hand 1")
	if inv_ui != null:
		inv_ui.quick_move(&"hand", 0)
		check(p.inventory.hand_slots[0] == null and p.inventory.pack_slots[0] == fan, "quick_move moves fan from hand_slots[0] to pack_slots[0]")
		inv_ui.click_slot(&"pack", 0)
		inv_ui.click_slot(&"hand", 1)
		check(p.inventory.pack_slots[0] == null and p.inventory.hand_slots[1] == fan, "click_slot selects pack[0] and moves fan to hand[1]")
		p.inventory.add_piece(Mat.TIMBER, 4)
		inv_ui.click_material(Mat.TIMBER)
		check(p.inventory.selected_material == Mat.TIMBER, "click_material updates selected_material to Timber")
		await process_frame
		check(pouch_label != null and "Timber" in pouch_label.text and "16/120" in pouch_label.text, "pouch badge updates to Timber and 16/120 (%s)" % [pouch_label.text if pouch_label else ""])
	p.inventory.take_slot(&"hand", 1)
	if is_instance_valid(fan):
		fan.queue_free()
	await step(2)

	print("held active-hand HUD display and auto-stow on inventory open")
	p.inventory.select_hand(0)
	var held_fan: RigidBody3D = DeviceTable.scene(&"fan").instantiate()
	held_fan.freeze = true
	c.parts.add_child(held_fan)
	held_fan.global_position = p.camera.global_position + Vector3(0, 0, -2.0)
	p.look_at_point(held_fan.global_position)
	await step(2)
	p.interaction.refresh_aim()
	p.interaction.handle_action(&"grab_rip", true)
	p.interaction.handle_action(&"grab_rip", false)
	await process_frame
	check(p.hand.is_holding() and p.interaction.held_hand_slot() == 0, "grabbed pocketable fan bound to active hand 0")
	check(slots != null and slots.get_child_count() == 2 and "fan" in (slots.get_child(0) as Label).text,
		"HUD bottom bar displays held pocketable fan in active hand slot (%s)" % [(slots.get_child(0) as Label).text if slots and slots.get_child_count() > 0 else ""])
	p.interaction.handle_action(&"inventory_toggle", true)
	await process_frame
	check(inv_ui != null and inv_ui.visible and not p.hand.is_holding() and p.inventory.hand_slots[0] == held_fan,
		"opening InventoryUI auto-stows held fan into hand_slots[0]")
	if inv_ui != null:
		inv_ui.quick_move(&"hand", 0)
		check(p.inventory.hand_slots[0] == null and p.inventory.pack_slots[0] == held_fan,
			"auto-stowed held fan can be quick-moved from hand_slots[0] to pack_slots[0]")
	p.interaction.handle_action(&"inventory_toggle", true)
	var cleanup_fan := p.inventory.take_slot(&"pack", 0)
	if is_instance_valid(cleanup_fan):
		cleanup_fan.queue_free()
	await step(2)
