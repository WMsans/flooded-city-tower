class_name Interaction
extends Node
## Modal input router for one player: owns the single crosshair raycast, dispatches unified actions to
## GameHand, Backpack, TearTool, and Player based on whether the hand is empty, holding, or rotating.

const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5"]
const SELECTED := preload("res://game/player/selected.tres")

var player: Player
var tear_progress := 0.0

var _aim := {}
var _rotating := false
var _primary_tearing := false
var _secondary_tearing := false
var _highlight_target: Node
var _highlighted: Array[GeometryInstance3D] = []
var _ray := PhysicsRayQueryParameters3D.new()


func _exit_tree() -> void:
	_clear_highlight()


func _ready() -> void:
	player = get_parent() as Player
	_ray.exclude = [player.get_rid()]


func _hand() -> GameHand:
	return player.hand as GameHand if player != null and is_instance_valid(player.hand) else null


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
	if p == null or p.has_meta("tk_no_grab"):
		return null
	return p


func _unhandled_input(e: InputEvent) -> void:
	if not player.is_local or not player.active or player.state == Player.DOWN:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e.is_action_pressed(&"rotate_hold"):
		handle_action(&"rotate_hold", true)
		return
	if e.is_action_released(&"rotate_hold"):
		handle_action(&"rotate_hold", false)
		return
	if e.is_action_pressed(&"primary"):
		handle_action(&"primary", true)
		return
	if e.is_action_released(&"primary"):
		handle_action(&"primary", false)
		return
	if e.is_action_pressed(&"secondary"):
		handle_action(&"secondary", true)
		return
	if e.is_action_released(&"secondary"):
		handle_action(&"secondary", false)
		return
	for a: StringName in [&"interact", &"pocket_detach", &"drop_slot", &"scroll_up", &"scroll_down",
			&"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5",
			&"move_left", &"move_right", &"move_forward", &"move_back"]:
		if e.is_action_pressed(a):
			handle_action(a, true)
			return


func handle_action(action: StringName, pressed: bool = true) -> bool:
	var hand := _hand()
	var pack := player.get("backpack") as Backpack
	if action == &"rotate_hold":
		_rotating = pressed
		return true
	if action == &"primary" and not pressed:
		_primary_tearing = false
		if not _secondary_tearing:
			player.tear_tool.reset_hold()
			tear_progress = 0.0
		return true
	if action == &"secondary" and not pressed:
		_secondary_tearing = false
		if not _primary_tearing:
			player.tear_tool.reset_hold()
			tear_progress = 0.0
		return true
	if not pressed or pack == null:
		return false

	if hand != null and hand.is_holding():
		return _handle_holding(action, hand, pack)
	return _handle_empty(action, hand, pack)


func _handle_holding(action: StringName, hand: GameHand, pack: Backpack) -> bool:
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
		&"primary":
			hand.release()
			return true
		&"secondary":
			hand.throw()
			return true
		&"scroll_up":
			hand.adjust_distance(0.5)
			return true
		&"scroll_down":
			hand.adjust_distance(-0.5)
			return true
		&"interact":
			var cand := hand.get_bond_candidate()
			var ok := hand.bond()
			if ok and cand.get("anchor", false):
				hand.release()
			return ok
		&"pocket_detach":
			if player.city and is_instance_valid(hand.part) and (not player.city.bonds.get_bonds(hand.part).is_empty() or hand.part.freeze):
				hand.unbond()
				return true
			return pack.add(hand.get_held())
	return false


func _handle_empty(action: StringName, hand: GameHand, pack: Backpack) -> bool:
	match action:
		&"primary":
			if hand != null and _aimed_grabbable() != null:
				return hand.grab()
			if not _aim.is_empty() and not (_aim.collider is RigidBody3D):
				_primary_tearing = true
				return true
			return false
		&"secondary":
			if pack.active_is(&"bucket"):
				return pack.use_bucket()
			if not _aim.is_empty() and is_instance_valid(_aim.collider):
				if _aim.collider is RigidBody3D:
					var part := player.city.bonds.part_from_hit(_aim.collider, _aim.shape) if player.city else null
					if part == null or player.city.bridge.fragment_of(part) == null:
						return false
				_secondary_tearing = true
				return true
			return false
		&"interact":
			pack.interact()
			return true
		&"pocket_detach":
			var target := _aimed_part_within(Backpack.REACH)
			return pack.add(target as Node3D) if target is Node3D else false
		&"drop_slot":
			return pack.take(pack.active) != null
		&"scroll_up":
			pack.cycle_slot(-1)
			return true
		&"scroll_down":
			pack.cycle_slot(1)
			return true
	var idx := SLOT_ACTIONS.find(action)
	if idx >= 0:
		pack.select_slot(idx)
		return true
	return false


func _physics_process(dt: float) -> void:
	if not player.active or player.state == Player.DOWN or (player.is_local and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		_primary_tearing = false
		_secondary_tearing = false
		_rotating = false
		player.tear_tool.reset_hold()
		tear_progress = 0.0
		_clear_highlight()
		return
	refresh_aim()
	var hand := _hand()
	if hand != null and hand.is_holding():
		_primary_tearing = false
		_secondary_tearing = false
		player.tear_tool.reset_hold()
		tear_progress = 0.0
		_clear_highlight()
		return
	_rotating = false
	_update_highlight(_selected_target())
	if _primary_tearing:
		var terrain_hit := _aim if not _aim.is_empty() and is_instance_valid(_aim.collider) and not (_aim.collider is RigidBody3D) else {}
		tear_progress = player.tear_tool.step_hold(dt, true, true, terrain_hit)
	elif _secondary_tearing:
		tear_progress = player.tear_tool.step_hold(dt, true, false, _aim)
	else:
		tear_progress = 0.0


func _selected_target() -> Node:
	if player == null or player.city == null:
		return null
	var n := _aimed_part_within(Backpack.REACH)
	if n != null:
		if not _interact_label(n).is_empty():
			return n
		var pack := player.get("backpack") as Backpack
		if pack != null and Backpack.pocketable(player.city, n) and pack.slots.has(null):
			return n
	return _aimed_grabbable()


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
	if player == null or not player.active or player.state == Player.DOWN or player.city == null:
		return []
	var hand := _hand()
	var pack := player.get("backpack") as Backpack
	if pack == null:
		return []
	if hand != null and hand.is_holding():
		return _holding_prompts(hand, pack)
	return _empty_prompts(pack)


func _holding_prompts(hand: GameHand, pack: Backpack) -> Array[Dictionary]:
	if is_rotating():
		return [_p("WASD", "Rotate")]
	var out: Array[Dictionary] = []
	if not hand.immovable:
		var cand := hand.get_bond_candidate()
		if not cand.is_empty():
			out.append(_p("E", "Anchor" if cand.get("anchor", false) else "Glue", &"glue"))
	if is_instance_valid(hand.part):
		if not player.city.bonds.get_bonds(hand.part).is_empty() or hand.part.freeze:
			out.append(_p("F", "Detach"))
		elif Backpack.pocketable(player.city, hand.part) and pack.slots.has(null):
			out.append(_p("F", "Pocket"))
	if out.size() < 2 and not hand.immovable:
		out.append(_p("R", "Rotate"))
	return out.slice(0, 2)


func _empty_prompts(pack: Backpack) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := _aimed_part_within(Backpack.REACH)
	if n != null:
		var interact_label := _interact_label(n)
		if not interact_label.is_empty():
			out.append(_p("E", interact_label))
		if out.size() < 2 and Backpack.pocketable(player.city, n) and pack.slots.has(null):
			out.append(_p("F", "Pocket"))
	if out.size() < 2 and _aimed_grabbable() != null:
		out.append(_p("LMB", "Grab"))
	if out.size() < 2 and pack.active_is(&"bucket"):
		var b: Bucket = pack.slots[pack.active]
		if b.full:
			out.append(_p("RMB", "Splash"))
		else:
			var cam := player.camera
			var ahead := cam.global_position - cam.global_basis.z * Backpack.REACH
			if player.city.flood.depth_at(ahead + Vector3.DOWN) > 0.0:
				out.append(_p("RMB", "Fill"))
	return out.slice(0, 2)


static func _interact_label(n: Node) -> String:
	if n.has_method(&"open"):
		return "Open"
	if n.is_in_group(&"backpack_item"):
		return "Equip"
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
