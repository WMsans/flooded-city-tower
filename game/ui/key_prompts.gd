class_name KeyPrompts
extends HFlowContainer
## Expandable center-bottom contextual key reminder row in PEAK Field-Guide style.
## Keeps 1-2 prompts in one centered row flush at the bottom edge and wraps wider prompt sets
## upward into centered rows inside the safe lane between BarStack and the right edge.

const KEY_PROMPT_SCENE := preload("res://game/ui/key_prompt.tscn")
const MAX_VISIBLE := 3
const BOTTOM_MARGIN := 28.0
const BAR_CLEAR_X := 404.0 ## 28 px left margin + 360 px BarStack + 16 px breathing room
const MIN_SAFE_WIDTH := 180.0
const NARROW_BOTTOM_MARGIN := 152.0 ## clears BarStack + ChemRow on very narrow viewports

var _entries: Array[Dictionary] = [] ## {id, action, priority, evaluate}, sorted descending by priority
var _slots: Array[KeyPrompt] = []
var _key_cache: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	for child in get_children():
		if child is KeyPrompt:
			_slots.append(child as KeyPrompt)
	_register_defaults()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_layout_bounds):
		vp.size_changed.connect(_update_layout_bounds)
	_update_layout_bounds()


## Registers (or replaces) a contextual key prompt entry.
## `evaluate` takes `(player: Player)` and returns either `""` (inactive), a verb `String`,
## or `{"verb": String, "dimmed": bool}`.
func register_prompt(id: StringName, action: StringName, priority: int, evaluate: Callable) -> void:
	unregister_prompt(id)
	_entries.append({
		"id": id,
		"action": action,
		"priority": priority,
		"evaluate": evaluate,
	})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.priority) > int(b.priority)
	)


func unregister_prompt(id: StringName) -> void:
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i].id == id:
			_entries.remove_at(i)


## Clears cached InputMap labels so runtime rebindings appear on the next step.
func refresh_key_labels() -> void:
	_key_cache.clear()


func step(dt: float, player: Player) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for slot in _slots:
			var act := slot.action_name()
			if slot.is_active() and act != &"" and InputMap.has_action(act) and Input.is_action_just_pressed(act):
				slot.notify_pressed()

	var active: Array[Dictionary] = []
	if player != null and player.active and player.state != Player.DEAD:
		for entry in _entries:
			var eval_fn: Callable = entry.evaluate
			if not eval_fn.is_valid():
				continue
			var res: Variant = eval_fn.call(player)
			var verb := ""
			var dimmed := false
			if res is String:
				verb = res
			elif res is Dictionary:
				verb = String((res as Dictionary).get("verb", ""))
				dimmed = bool((res as Dictionary).get("dimmed", false))
			if verb.is_empty():
				continue
			active.append({
				"id": entry.id,
				"action": entry.action,
				"verb": verb,
				"dimmed": dimmed,
			})
			if active.size() >= MAX_VISIBLE:
				break

	_ensure_pool(active.size())
	var active_ids := {}
	for item in active:
		active_ids[item.id] = true

	var assigned: Dictionary = {} ## StringName -> KeyPrompt
	for slot in _slots:
		var sid := slot.prompt_id()
		if sid != &"" and active_ids.has(sid) and not assigned.has(sid):
			assigned[sid] = slot
		elif slot.is_active():
			slot.deactivate()

	for idx in active.size():
		var item: Dictionary = active[idx]
		var slot: KeyPrompt = assigned.get(item.id)
		if slot == null:
			slot = _claim_free_slot(assigned)
			assigned[item.id] = slot
		slot.bind(item.id, item.action, _cached_key_text(item.action), item.verb, item.dimmed)
		if slot.get_index() != idx:
			move_child(slot, idx)

	for slot in _slots:
		slot.step_visual(dt)


func _register_defaults() -> void:
	register_prompt(&"interact", &"interact", 100, func(p: Player) -> String:
		var pickup := p.nearest_interactable()
		if pickup == null:
			return ""
		return "Open" if pickup.state == Pickup.State.CLOSED else "Take"
	)
	register_prompt(&"toy_throw", &"spray", 95, func(p: Player) -> String:
		return "Throw" if p.held_toy != null and is_instance_valid(p.held_toy) else ""
	)
	register_prompt(&"toy_hold", &"dive", 90, func(p: Player) -> String:
		if p.held_toy != null and is_instance_valid(p.held_toy):
			return "Release"
		return "Hold" if p.can_hold_toy() else ""
	)
	register_prompt(&"climb_down", &"dive", 80, func(p: Player) -> String:
		return "Climb Down" if p.climb != null and p.climb.can_edge_descend() else ""
	)
	register_prompt(&"climb_lunge", &"sprint", 70, func(p: Player) -> Dictionary:
		if p.climb == null or not p.climb.can_climb_lunge():
			return {}
		return {"verb": "Lunge", "dimmed": not p.climb.is_lunge_ready()}
	)
	register_prompt(&"climb", &"jump", 65, func(p: Player) -> String:
		return "Climb" if p.climb != null and p.climb.can_climb_grab() else ""
	)
	register_prompt(&"climb_kick", &"jump", 60, func(p: Player) -> String:
		return "Jump Off" if p.climb != null and p.climb.can_climb_kick() else ""
	)
	register_prompt(&"climb_drop", &"dive", 50, func(p: Player) -> String:
		return "Drop" if p.climb != null and p.climb.can_climb_drop() else ""
	)


func _ensure_pool(needed: int) -> void:
	while _slots.size() < needed:
		var slot: KeyPrompt = KEY_PROMPT_SCENE.instantiate()
		add_child(slot)
		_slots.append(slot)


func _claim_free_slot(assigned: Dictionary) -> KeyPrompt:
	var best: KeyPrompt = null
	var best_val := INF
	for slot in _slots:
		if assigned.values().has(slot):
			continue
		if not slot.is_active() and not slot.visible:
			return slot
		if not slot.is_active() and slot.show_value() < best_val:
			best_val = slot.show_value()
			best = slot
	if best != null:
		return best
	var extra: KeyPrompt = KEY_PROMPT_SCENE.instantiate()
	add_child(extra)
	_slots.append(extra)
	return extra


func _update_layout_bounds() -> void:
	var vw := get_viewport_rect().size.x
	if vw <= 0.0:
		return
	var safe_w := vw - 2.0 * BAR_CLEAR_X
	if safe_w >= MIN_SAFE_WIDTH:
		offset_left = -safe_w * 0.5
		offset_right = safe_w * 0.5
		offset_top = -BOTTOM_MARGIN
		offset_bottom = -BOTTOM_MARGIN
	else:
		var wide_w := maxf(vw - 56.0, 120.0)
		offset_left = -wide_w * 0.5
		offset_right = wide_w * 0.5
		offset_top = -NARROW_BOTTOM_MARGIN
		offset_bottom = -NARROW_BOTTOM_MARGIN


func _cached_key_text(action: StringName) -> String:
	if _key_cache.has(action):
		return String(_key_cache[action])
	var label := action_key_text(action)
	_key_cache[action] = label
	return label


static func action_key_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return String(action).to_upper()
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var key_ev := ev as InputEventKey
			var code: Key = key_ev.physical_keycode
			if code != KEY_NONE and DisplayServer.get_name() != "headless":
				var mapped := DisplayServer.keyboard_get_keycode_from_physical(code)
				if mapped != KEY_NONE:
					code = mapped
			if code == KEY_NONE:
				code = key_ev.keycode if key_ev.keycode != KEY_NONE else key_ev.key_label
			return _format_key(code)
		if ev is InputEventMouseButton:
			match (ev as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT:
					return "LMB"
				MOUSE_BUTTON_RIGHT:
					return "RMB"
				MOUSE_BUTTON_MIDDLE:
					return "MMB"
				MOUSE_BUTTON_WHEEL_UP:
					return "Wheel Up"
				MOUSE_BUTTON_WHEEL_DOWN:
					return "Wheel Down"
	return String(action).to_upper()


static func _format_key(code: Key) -> String:
	match code:
		KEY_CTRL:
			return "Ctrl"
		KEY_SHIFT:
			return "Shift"
		KEY_ALT:
			return "Alt"
		KEY_META:
			return "Meta"
		KEY_SPACE:
			return "Space"
		KEY_ESCAPE:
			return "Esc"
		KEY_TAB:
			return "Tab"
		KEY_ENTER, KEY_KP_ENTER:
			return "Enter"
		KEY_BACKSPACE:
			return "Bksp"
	var text := OS.get_keycode_string(code)
	return text if not text.is_empty() else "?"
