class_name Interaction
extends Node
## Cohesive DK Bananza input router: owns the crosshair raycast, dispatches dig/spray/grab-rip/BotW-pickup/slot
## actions to DigTool, Sprayer, TearTool, GameHand, and Inventory without tool mode switching.

signal inventory_toggled(open: bool)

const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2"]
const SELECTED := preload("res://game/player/selected.tres")
const DEBRIS_PICKUP_RANGE := 3.5
const DEBRIS_CONE_RADIUS := 0.45
const PICKUP_REPEAT_INTERVAL := 0.08
const PUSH_PULL_STEP := 0.5

var player: Player
var tear_progress := 0.0
var inventory_open := false

var _aim := {}
var _rotating := false
var _digging := false
var _spraying := false
var _ripping := false
var _interacting := false
var _interact_cooldown := 0.0
var _held_hand_slot := -1
var _highlight_target: Node
var _highlighted: Array[GeometryInstance3D] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _cone_capsule := CapsuleShape3D.new()
var _cone_query := PhysicsShapeQueryParameters3D.new()


func _exit_tree() -> void:
	_clear_highlight()


func _ready() -> void:
	player = get_parent() as Player
	_ray.exclude = [player.get_rid()]
	_ray.collision_mask = 1 | 2 | 4
	_cone_capsule.radius = DEBRIS_CONE_RADIUS
	_cone_query.shape = _cone_capsule
	_cone_query.collision_mask = TerrainDebris.DEBRIS_LAYER
	_cone_query.exclude = [player.get_rid()]


func _hand() -> GameHand:
	return player.hand as GameHand if player != null and is_instance_valid(player.hand) else null


func _inv() -> Inventory:
	return player.inventory if player != null and is_instance_valid(player.inventory) else null


func held_hand_slot() -> int:
	var hand := _hand()
	if hand == null or not hand.is_holding() or _held_hand_slot < 0:
		return -1
	return _held_hand_slot


func held_hand_item() -> Node3D:
	if held_hand_slot() < 0:
		return null
	var hand := _hand()
	var held := hand.get_held() if hand else null
	return held if is_instance_valid(held) else null


func _set_held_hand_slot(slot: int) -> void:
	if _held_hand_slot == slot:
		return
	_held_hand_slot = slot
	var inv := _inv()
	if inv != null:
		inv.changed.emit()


func is_rotating() -> bool:
	var hand := _hand()
	return _rotating and hand != null and hand.is_holding() and not hand.immovable


func set_rotating(on: bool) -> void:
	_rotating = on


func refresh_aim() -> void:
	if player == null or player.camera == null or not player.is_inside_tree():
		_aim = {}
		return
	var hand := _hand()
	var reach := hand.max_grab_distance if hand else 30.0
	var cam := player.camera
	_ray.from = cam.global_position
	_ray.to = cam.global_position - cam.global_basis.z * reach
	_aim = player.get_world_3d().direct_space_state.intersect_ray(_ray)


func _aimed_part_within(max_dist: float) -> Node:
	if _aim.is_empty() or player.city == null or not is_instance_valid(_aim.collider):
		return null
	if player.camera.global_position.distance_to(_aim.position) > max_dist:
		return null
	if _aim.collider is RigidBody3D:
		return player.city.bonds.part_from_hit(_aim.collider, _aim.shape)
	return _aim.collider


func _aimed_grabbable() -> RigidBody3D:
	if _aim.is_empty() or player.city == null or not is_instance_valid(_aim.collider) or not (_aim.collider is RigidBody3D):
		return null
	var p := player.city.bonds.part_from_hit(_aim.collider, _aim.shape)
	if p == null or p.has_meta("tk_no_grab") or p.has_meta(&"terrain_piece"):
		return null
	return p


func _aimed_debris() -> RigidBody3D:
	if player == null or player.camera == null or player.city == null or not player.is_inside_tree():
		return null
	var cam := player.camera
	var from := cam.global_position
	var dir := -cam.global_basis.z.normalized()
	var max_dist := DEBRIS_PICKUP_RANGE
	if not _aim.is_empty() and is_instance_valid(_aim.collider):
		max_dist = minf(max_dist, from.distance_to(_aim.position) + 0.15)
	if max_dist < 0.05:
		return null
	var space := player.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * max_dist, TerrainDebris.DEBRIS_LAYER)
	ray.exclude = [player.get_rid()]
	var hit := space.intersect_ray(ray)
	if not hit.is_empty() and _is_valid_debris(hit.collider):
		return hit.collider as RigidBody3D

	var up_ref := Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD
	var x_axis := dir.cross(up_ref).normalized()
	var z_axis := x_axis.cross(dir).normalized()
	_cone_capsule.height = maxf(max_dist, DEBRIS_CONE_RADIUS * 2.0 + 0.02)
	_cone_query.transform = Transform3D(Basis(x_axis, dir, z_axis).orthonormalized(), from + dir * (max_dist * 0.5))
	var hits := space.intersect_shape(_cone_query, 16)
	var best: RigidBody3D = null
	var best_score := INF
	for h: Dictionary in hits:
		var body := h.get("collider") as RigidBody3D
		if not _is_valid_debris(body):
			continue
		var rel := body.global_position - from
		var along := rel.dot(dir)
		if along < -0.15 or along > max_dist + 0.25:
			continue
		var perp_sq := (rel - dir * along).length_squared()
		var score := perp_sq + along * 0.02
		if score < best_score:
			best_score = score
			best = body
	return best


static func _is_valid_debris(n: Variant) -> bool:
	return n is RigidBody3D and is_instance_valid(n) and not (n as RigidBody3D).is_queued_for_deletion() and (n as RigidBody3D).has_meta(&"terrain_piece")


func _unhandled_input(e: InputEvent) -> void:
	if not player.is_local or not player.active or player.state == Player.DOWN:
		return
	if e.is_action_pressed(&"inventory_toggle"):
		handle_action(&"inventory_toggle", true)
		return
	if inventory_open and e.is_action_pressed(&"ui_cancel"):
		handle_action(&"inventory_toggle", true)
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		return
	if inventory_open or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	for held_action: StringName in [&"rotate_hold", &"primary", &"secondary", &"grab_rip", &"interact"]:
		if e.is_action_pressed(held_action):
			handle_action(held_action, true)
			return
		if e.is_action_released(held_action):
			handle_action(held_action, false)
			return
	for a: StringName in [&"shove", &"detach", &"drop_slot", &"scroll_up", &"scroll_down",
			&"slot_1", &"slot_2",
			&"move_left", &"move_right", &"move_forward", &"move_back"]:
		if e.is_action_pressed(a):
			handle_action(a, true)
			return


func handle_action(action: StringName, pressed: bool = true) -> bool:
	if action == &"inventory_toggle":
		if not pressed:
			return false
		_toggle_inventory()
		return true
	if not pressed:
		return _handle_release(action)
	if inventory_open or player == null or not player.active or player.state == Player.DOWN:
		return false
	if action == &"rotate_hold":
		_rotating = true
		return true
	if action == &"shove":
		(player.get_node(^"Shove") as Shove).shove()
		return true

	var hand := _hand()
	var inv := _inv()
	if inv == null:
		return false
	if hand != null and hand.is_holding():
		return _handle_holding(action, hand, inv)
	return _handle_empty(action, hand, inv)


func _handle_release(action: StringName) -> bool:
	match action:
		&"rotate_hold":
			_rotating = false
			return true
		&"primary":
			_digging = false
			return true
		&"secondary":
			_spraying = false
			return true
		&"grab_rip":
			_ripping = false
			if player and player.tear_tool:
				player.tear_tool.reset_hold()
			tear_progress = 0.0
			return true
		&"interact":
			_interacting = false
			_interact_cooldown = 0.0
			return true
	return false


func _toggle_inventory() -> void:
	inventory_open = not inventory_open
	if inventory_open:
		_reset_holds()
		var hand := _hand()
		var inv := _inv()
		if hand != null and inv != null and player != null and player.city != null \
				and hand.is_holding() and _held_hand_slot >= 0 \
				and Inventory.pocketable(player.city, hand.get_held()):
			var slot := _held_hand_slot
			var held := hand.get_held()
			_held_hand_slot = -1
			if inv.stow_item(held, &"hand", slot):
				if hand.is_holding():
					hand.release()
			else:
				_held_hand_slot = slot
		if player != null and player.is_local:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif player != null and player.is_local:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	inventory_toggled.emit(inventory_open)


func _handle_holding(action: StringName, hand: GameHand, inv: Inventory) -> bool:
	if is_rotating():
		match action:
			&"move_left":
				hand.rotate_held(Vector3.UP, 1)
				return true
			&"move_right":
				hand.rotate_held(Vector3.UP, -1)
				return true
			&"move_forward":
				hand.rotate_held(Vector3.RIGHT, 1)
				return true
			&"move_back":
				hand.rotate_held(Vector3.RIGHT, -1)
				return true
	match action:
		&"primary", &"grab_rip", &"drop_slot":
			hand.release()
			_set_held_hand_slot(-1)
			return true
		&"secondary":
			hand.release()
			_set_held_hand_slot(-1)
			return true
		&"scroll_up":
			hand.adjust_distance(PUSH_PULL_STEP)
			return true
		&"scroll_down":
			hand.adjust_distance(-PUSH_PULL_STEP)
			return true
		&"interact":
			return _interact_holding(hand)
		&"detach":
			if player.city and is_instance_valid(hand.part) and (not player.city.bonds.get_bonds(hand.part).is_empty() or hand.part.freeze):
				hand.unbond()
				return true
			return false
	var idx := SLOT_ACTIONS.find(action)
	if idx >= 0:
		return _switch_hand_slot(idx, hand, inv)
	return false


func _interact_holding(hand: GameHand) -> bool:
	if hand.part is Bucket:
		var bucket := hand.part as Bucket
		var cam := player.camera
		var ahead := cam.global_position - cam.global_basis.z * Inventory.REACH
		if bucket.full:
			var hit := player.city.world.raycast(cam.global_position, -cam.global_basis.z, Inventory.REACH * 2.0)
			bucket.splash(player.city, hit.get("position", ahead))
			return true
		if _can_fill_bucket(bucket):
			var fill_hit := player.city.world.raycast(cam.global_position, -cam.global_basis.z, Inventory.REACH)
			if not bucket.fill(player.city, bucket.global_position):
				if fill_hit.is_empty() or not bucket.fill(player.city, fill_hit.position):
					bucket.fill(player.city, ahead + Vector3.DOWN)
			return true
	var cand := hand.get_bond_candidate()
	var ok := hand.bond()
	if ok:
		_set_held_hand_slot(-1)
		if cand.get("anchor", false):
			hand.release()
	return ok


func _handle_empty(action: StringName, hand: GameHand, inv: Inventory) -> bool:
	match action:
		&"primary":
			if _grab_aimed(hand):
				return true
			_digging = true
			if player.dig_tool:
				player.dig_tool.step(0.0, true)
			return true
		&"secondary":
			_spraying = true
			if player.sprayer:
				player.sprayer.step(0.0, true)
			return true
		&"grab_rip":
			if _grab_aimed(hand):
				return true
			if player.state == Player.CLIMB or hand == null:
				return false
			if not _aim.is_empty() and is_instance_valid(_aim.collider):
				if _aim.collider is RigidBody3D:
					hand._flash_build(_aim.collider)
					return false
				_ripping = true
				return true
			return false
		&"interact":
			_interacting = true
			_interact_cooldown = PICKUP_REPEAT_INTERVAL
			if inv.pouch_total() < Inventory.POUCH_CAPACITY:
				var debris := _aimed_debris()
				if debris != null:
					return _pickup_debris(debris, inv)
			inv.interact()
			return true
		&"drop_slot":
			return inv.take_slot(&"hand", inv.active_hand) != null
		&"scroll_up":
			inv.cycle_material(-1)
			return true
		&"scroll_down":
			inv.cycle_material(1)
			return true
	var idx := SLOT_ACTIONS.find(action)
	if idx >= 0:
		return _switch_hand_slot(idx, hand, inv)
	return false


func _switch_hand_slot(idx: int, hand: GameHand, inv: Inventory) -> bool:
	if hand != null and hand.is_holding():
		var held := hand.get_held()
		if idx == inv.active_hand and (_held_hand_slot == idx or inv.hand_slots[idx] == null):
			_set_held_hand_slot(idx if Inventory.pocketable(player.city, held) and inv.hand_slots[idx] == null else -1)
			return true
		if not Inventory.pocketable(player.city, held):
			return false
		var stow_idx := _held_hand_slot if _held_hand_slot >= 0 else inv.active_hand
		if inv.hand_slots[stow_idx] != null:
			var alt := 1 - stow_idx
			if inv.hand_slots[alt] == null:
				stow_idx = alt
			else:
				return false
		var prev_slot := _held_hand_slot
		_held_hand_slot = -1
		if not inv.stow_item(held, &"hand", stow_idx):
			_held_hand_slot = prev_slot
			return false
		if hand.is_holding():
			hand.release()
	inv.select_hand(idx)
	if player.state != Player.CLIMB and inv.hand_slots[idx] != null and hand != null:
		var taken := inv.take_slot(&"hand", idx)
		if taken is RigidBody3D and _grab_body(hand, taken as RigidBody3D):
			_set_held_hand_slot(idx)
	return true


func _pickup_debris(piece: RigidBody3D, inv: Inventory) -> bool:
	if piece == null or not is_instance_valid(piece) or piece.is_queued_for_deletion():
		return false
	if inv.pouch_total() >= Inventory.POUCH_CAPACITY:
		return false
	var mat_id := int(piece.get_meta(&"material_id", -1))
	var value := int(piece.get_meta(&"piece_value", 1))
	if mat_id < 0 or value <= 0:
		return false
	var added := inv.add_piece(mat_id, value)
	if added <= 0:
		return false
	piece.queue_free()
	return true


func _grab_body(hand: GameHand, target: RigidBody3D, hit_dist := -1.0) -> bool:
	if hand == null or target == null or not is_instance_valid(target) or target.has_meta("tk_no_grab"):
		return false
	if not hand._bind():
		return false
	hand.release()
	var dist := hit_dist if hit_dist >= 0.0 else (hand.camera.global_position.distance_to(target.global_position) if hand.camera else 2.0)
	hand.hold_distance = clampf(dist, hand.near_distance, hand.far_distance)
	hand.part = target
	hand._hold()
	var why := hand._why_not()
	if why:
		hand.let_go(why)
		return false
	hand._shoved = null
	hand._moved = 0.0
	return true


## Grab the part under the crosshair into the hand: F when nothing grabbable is aimed at or the grab is refused.
func _grab_aimed(hand: GameHand) -> bool:
	if hand == null or player.state == Player.CLIMB:
		return false
	var target := _aimed_grabbable()
	if target == null:
		return false
	if not _grab_body(hand, target, player.camera.global_position.distance_to(_aim.position)):
		return false
	_bind_held_to_slot(hand)
	return true


func _bind_held_to_slot(hand: GameHand) -> void:
	var inv := _inv()
	if inv == null or hand == null or not hand.is_holding() or player.city == null:
		_set_held_hand_slot(-1)
		return
	if not Inventory.pocketable(player.city, hand.get_held()):
		_set_held_hand_slot(-1)
		return
	if inv.hand_slots[inv.active_hand] == null:
		_set_held_hand_slot(inv.active_hand)
		return
	var alt := 1 - inv.active_hand
	if inv.hand_slots[alt] == null:
		_held_hand_slot = alt
		inv.select_hand(alt)
		return
	_set_held_hand_slot(-1)


func _physics_process(dt: float) -> void:
	var hand := _hand()
	if player == null or not player.active or player.state == Player.DOWN or inventory_open \
			or (player.is_local and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		if hand == null or not hand.is_holding():
			_set_held_hand_slot(-1)
		_reset_holds()
		if player and player.dig_tool:
			player.dig_tool.step(dt, false)
		if player and player.sprayer:
			player.sprayer.step(dt, false)
		_clear_highlight()
		return
	refresh_aim()
	var inv := _inv()
	if hand != null and hand.is_holding():
		_digging = false
		_spraying = false
		_ripping = false
		_interacting = false
		_interact_cooldown = 0.0
		player.tear_tool.reset_hold()
		tear_progress = 0.0
		if player.dig_tool:
			player.dig_tool.step(dt, false)
		if player.sprayer:
			player.sprayer.step(dt, false)
		_clear_highlight()
		return
	_set_held_hand_slot(-1)
	_rotating = false
	_update_highlight(_selected_target())
	if player.dig_tool:
		player.dig_tool.step(dt, _digging)
	if player.sprayer:
		player.sprayer.step(dt, _spraying)
	if _interacting:
		_interact_cooldown -= dt
		if _interact_cooldown <= 0.0:
			_interact_cooldown = PICKUP_REPEAT_INTERVAL
			if inv != null and inv.pouch_total() < Inventory.POUCH_CAPACITY:
				var debris := _aimed_debris()
				if debris != null:
					_pickup_debris(debris, inv)
	if player.state == Player.CLIMB:
		_ripping = false
		player.tear_tool.reset_hold()
		tear_progress = 0.0
	elif _ripping:
		var terrain_hit := _aim if not _aim.is_empty() and is_instance_valid(_aim.collider) and not (_aim.collider is RigidBody3D) else {}
		var ripped := _step_rip(dt, terrain_hit)
		if ripped != null and hand != null:
			_ripping = false
			player.tear_tool.reset_hold()
			tear_progress = 0.0
			if _grab_body(hand, ripped):
				_bind_held_to_slot(hand)
	else:
		tear_progress = 0.0


func _step_rip(dt: float, terrain_hit: Dictionary) -> RigidBody3D:
	if player.city == null or player.city.bridge == null:
		tear_progress = player.tear_tool.step_hold(dt, true, true, terrain_hit)
		return null
	var ripped: Array[RigidBody3D] = []
	var on_part := func(part: RigidBody3D, _frag: RefCounted) -> void:
		ripped.append(part)
	var bridge := player.city.bridge
	bridge.part_made.connect(on_part)
	tear_progress = player.tear_tool.step_hold(dt, true, true, terrain_hit)
	bridge.part_made.disconnect(on_part)
	return ripped[0] if not ripped.is_empty() and is_instance_valid(ripped[0]) else null


func _reset_holds() -> void:
	_digging = false
	_spraying = false
	_ripping = false
	_interacting = false
	_interact_cooldown = 0.0
	_rotating = false
	if player and player.tear_tool:
		player.tear_tool.reset_hold()
	tear_progress = 0.0


func _selected_target() -> Node:
	if player == null or player.city == null:
		return null
	var inv := _inv()
	if inv != null and inv.pouch_total() < Inventory.POUCH_CAPACITY:
		var debris := _aimed_debris()
		if debris != null:
			return debris
	var n := _aimed_part_within(Inventory.REACH)
	if n != null and not _interact_label(n).is_empty():
		return n
	if player.state != Player.CLIMB:
		return _aimed_grabbable()
	return null


func _update_highlight(target: Node) -> void:
	if target == _highlight_target:
		return
	_clear_highlight()
	if target == null or not is_instance_valid(target):
		return
	_highlight_target = target
	var nodes: Array[Node] = []
	if target is RigidBody3D and player.city != null:
		var parts := player.city.bonds.get_parts(target)
		if not parts.is_empty():
			for part_node in parts:
				nodes.append(part_node)
		else:
			nodes.append(target)
	else:
		nodes.append(target)
	for node in nodes:
		for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
			if g.material_overlay == null:
				g.material_overlay = SELECTED
				_highlighted.append(g)


func _clear_highlight() -> void:
	for g in _highlighted:
		if is_instance_valid(g) and g.material_overlay == SELECTED:
			g.material_overlay = null
	_highlighted.clear()
	_highlight_target = null


## Returns at most 2 contextual reticle prompts: {key: String, label: String, accent: StringName}.
func prompts() -> Array[Dictionary]:
	if player == null or not player.active or player.state == Player.DOWN or player.city == null or inventory_open:
		return []
	var hand := _hand()
	var inv := _inv()
	if inv == null:
		return []
	if hand != null and hand.is_holding():
		return _holding_prompts(hand)
	return _empty_prompts(inv)


func _holding_prompts(hand: GameHand) -> Array[Dictionary]:
	if is_rotating():
		return [_p("WASD", "Rotate")]
	var out: Array[Dictionary] = []
	if hand.part is Bucket:
		var bucket := hand.part as Bucket
		if bucket.full:
			out.append(_p("E", "Splash"))
		elif _can_fill_bucket(bucket):
			out.append(_p("E", "Fill"))
	if out.is_empty() and not hand.immovable:
		var cand := hand.get_bond_candidate()
		if not cand.is_empty():
			out.append(_p("E", "Anchor" if cand.get("anchor", false) else "Glue", &"glue"))
	if is_instance_valid(hand.part):
		if not player.city.bonds.get_bonds(hand.part).is_empty() or hand.part.freeze:
			out.append(_p("F", "Detach"))
	if out.size() < 2 and not hand.immovable:
		out.append(_p("R", "Rotate"))
	return out.slice(0, 2)


func _empty_prompts(inv: Inventory) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if inv.pouch_total() < Inventory.POUCH_CAPACITY:
		var debris := _aimed_debris()
		if debris != null:
			var mat_name := _material_name(int(debris.get_meta(&"material_id", -1)))
			out.append(_p("E", "Pick up %s" % mat_name))
	if out.is_empty():
		var n := _aimed_part_within(Inventory.REACH)
		if n != null:
			var interact_label := _interact_label(n)
			if not interact_label.is_empty():
				out.append(_p("E", interact_label))
	if out.size() < 2 and player.state != Player.CLIMB and _aimed_grabbable() != null:
		out.append(_p("LMB", "Grab"))
	return out.slice(0, 2)


func _can_fill_bucket(bucket: Bucket) -> bool:
	if player == null or player.city == null or player.camera == null or bucket == null:
		return false
	if player.city.flood.depth_at(bucket.global_position) > 0.0:
		return true
	var cam := player.camera
	var ahead := cam.global_position - cam.global_basis.z * Inventory.REACH
	if player.city.flood.depth_at(ahead + Vector3.DOWN) > 0.0:
		return true
	if Bucket._oil_at(player.city, bucket.global_position):
		return true
	var hit := player.city.world.raycast(cam.global_position, -cam.global_basis.z, Inventory.REACH)
	return not hit.is_empty() and Bucket._oil_at(player.city, hit.position)


func _material_name(mat_id: int) -> String:
	var mat_set := player.city.world.material_set if player != null and player.city != null and player.city.world != null else null
	if mat_set != null and mat_id >= 0 and mat_id < mat_set.materials.size():
		var def: VoxelMaterialDef = mat_set.materials[mat_id]
		if def != null and not def.name.is_empty():
			return def.name
	return "Material"


static func _interact_label(n: Node) -> String:
	if n.has_method(&"open"):
		return "Open"
	var has_usable := false
	var any_active := false
	for c in n.get_children():
		if c is TkDevice and not c.is_burned_out():
			has_usable = true
			if c.active:
				any_active = true
	if has_usable:
		return "Turn Off" if any_active else "Turn On"
	return ""


static func _p(key: String, label: String, accent: StringName = &"") -> Dictionary:
	return {"key": key, "label": label, "accent": accent}
