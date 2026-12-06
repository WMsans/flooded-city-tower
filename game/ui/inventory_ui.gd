class_name InventoryUI
extends PanelContainer
## Lightweight centered inventory overlay: 2 Hand slots, 4 Backpack slots, and selectable Terrain Pouch chips.

var inventory: Inventory:
	set(value):
		if inventory == value:
			return
		if inventory != null and inventory.changed.is_connected(refresh):
			inventory.changed.disconnect(refresh)
		inventory = value
		if inventory != null and not inventory.changed.is_connected(refresh):
			inventory.changed.connect(refresh)
		refresh()

var _built := false
var _selected := {}
var _hand_buttons: Array[Button] = []
var _pack_buttons: Array[Button] = []
var _pouch_header: Label
var _pouch_row: HFlowContainer

var _panel_style: StyleBoxFlat
var _slot_style: StyleBoxFlat
var _active_style: StyleBoxFlat
var _selected_style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_styles()
	_build_layout()
	_built = true
	visibility_changed.connect(_on_visibility_changed)
	refresh()


func _on_visibility_changed() -> void:
	if not visible:
		_selected.clear()
	else:
		refresh()


func _build_styles() -> void:
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.06, 0.09, 0.12, 0.90)
	_panel_style.border_color = Color(1.0, 1.0, 1.0, 0.25)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(10)
	add_theme_stylebox_override(&"panel", _panel_style)

	_slot_style = StyleBoxFlat.new()
	_slot_style.bg_color = Color(0.12, 0.16, 0.21, 0.95)
	_slot_style.border_color = Color(1.0, 1.0, 1.0, 0.22)
	_slot_style.set_border_width_all(1)
	_slot_style.set_corner_radius_all(6)

	_active_style = _slot_style.duplicate() as StyleBoxFlat
	_active_style.border_color = Color(0.95, 0.85, 0.42, 0.95)
	_active_style.set_border_width_all(2)

	_selected_style = _slot_style.duplicate() as StyleBoxFlat
	_selected_style.bg_color = Color(0.16, 0.30, 0.24, 0.95)
	_selected_style.border_color = Color(0.49, 0.95, 0.66, 1.0)
	_selected_style.set_border_width_all(2)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 16)
	margin.add_theme_constant_override(&"margin_right", 16)
	margin.add_theme_constant_override(&"margin_top", 14)
	margin.add_theme_constant_override(&"margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 10)
	margin.add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "Inventory"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", 16)
	header.add_child(title)
	var hint := Label.new()
	hint.text = "LMB: Swap  |  RMB: Quick Move"
	hint.add_theme_font_size_override(&"font_size", 11)
	hint.add_theme_color_override(&"font_color", Color(0.75, 0.80, 0.85, 0.85))
	header.add_child(hint)

	root.add_child(_section_label("Hands"))
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override(&"separation", 8)
	root.add_child(hand_row)
	for i in Inventory.HAND_SIZE:
		var btn := _make_slot_button(&"hand", i, Vector2(180, 38))
		hand_row.add_child(btn)
		_hand_buttons.append(btn)

	root.add_child(_section_label("Backpack"))
	var pack_row := HBoxContainer.new()
	pack_row.add_theme_constant_override(&"separation", 8)
	root.add_child(pack_row)
	for i in Inventory.PACK_SIZE:
		var btn := _make_slot_button(&"pack", i, Vector2(88, 38))
		pack_row.add_child(btn)
		_pack_buttons.append(btn)

	_pouch_header = _section_label("Terrain Pouch (0/%d)" % Inventory.POUCH_CAPACITY)
	root.add_child(_pouch_header)

	_pouch_row = HFlowContainer.new()
	_pouch_row.add_theme_constant_override(&"h_separation", 6)
	_pouch_row.add_theme_constant_override(&"v_separation", 6)
	root.add_child(_pouch_row)


func _section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", Color(0.78, 0.84, 0.89, 0.9))
	return lbl


func _make_slot_button(section: StringName, idx: int, min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = min_size
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.pressed.connect(click_slot.bind(section, idx))
	btn.gui_input.connect(_on_slot_gui_input.bind(section, idx))
	return btn


func _on_slot_gui_input(event: InputEvent, section: StringName, idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		quick_move(section, idx)
		accept_event()


## Refreshes slot buttons and pouch material chips from `inventory`.
func refresh() -> void:
	if not _built:
		return
	if not _selected.is_empty() and _slot_item(_selected["section"], _selected["idx"]) == null:
		_selected.clear()

	for i in _hand_buttons.size():
		var item: Variant = inventory.hand_slots[i] if inventory != null and i < inventory.hand_slots.size() else null
		var is_active := inventory != null and i == inventory.active_hand
		var is_sel := _is_selected(&"hand", i)
		var btn := _hand_buttons[i]
		btn.text = "%d: %s" % [i + 1, item_name(item)]
		_apply_slot_style(btn, is_sel, is_active)

	for i in _pack_buttons.size():
		var item: Variant = inventory.pack_slots[i] if inventory != null and i < inventory.pack_slots.size() else null
		var is_sel := _is_selected(&"pack", i)
		var btn := _pack_buttons[i]
		btn.text = item_name(item)
		_apply_slot_style(btn, is_sel, false)

	_refresh_pouch()


func _apply_slot_style(btn: Button, is_sel: bool, is_active: bool) -> void:
	var style := _selected_style if is_sel else (_active_style if is_active else _slot_style)
	btn.add_theme_stylebox_override(&"normal", style)
	btn.add_theme_stylebox_override(&"hover", style)
	btn.add_theme_stylebox_override(&"pressed", style)


func _refresh_pouch() -> void:
	for c in _pouch_row.get_children():
		_pouch_row.remove_child(c)
		c.queue_free()

	if inventory == null:
		_pouch_header.text = "Terrain Pouch (0/%d)" % Inventory.POUCH_CAPACITY
		return

	_pouch_header.text = "Terrain Pouch (%d/%d)" % [inventory.pouch_total(), Inventory.POUCH_CAPACITY]
	var mats: Array[int] = []
	for mat: Variant in inventory.pouch:
		if int(inventory.pouch[mat]) > 0:
			mats.append(int(mat))
	mats.sort()

	if mats.is_empty():
		var empty := Label.new()
		empty.text = "Empty"
		empty.add_theme_font_size_override(&"font_size", 12)
		empty.add_theme_color_override(&"font_color", Color(0.60, 0.65, 0.70, 0.8))
		_pouch_row.add_child(empty)
		return

	for mat_id in mats:
		var chip := Button.new()
		var count := int(inventory.pouch[mat_id])
		chip.text = "%s ×%d" % [material_name(mat_id), count]
		chip.add_theme_font_size_override(&"font_size", 12)
		var is_sel := mat_id == inventory.selected_material
		var base_color := material_color(mat_id)
		var chip_style := (_selected_style if is_sel else _slot_style).duplicate() as StyleBoxFlat
		if not is_sel:
			chip_style.border_color = base_color.lerp(Color.WHITE, 0.35)
		chip.add_theme_stylebox_override(&"normal", chip_style)
		chip.add_theme_stylebox_override(&"hover", chip_style)
		chip.add_theme_stylebox_override(&"pressed", chip_style)
		chip.pressed.connect(click_material.bind(mat_id))
		_pouch_row.add_child(chip)


## Selects a slot on first click, then swaps or moves into the second clicked slot via `inventory.move_item()`.
func click_slot(section: StringName, idx: int) -> void:
	if inventory == null or not _valid_slot(section, idx):
		return
	if _selected.is_empty():
		if _slot_item(section, idx) == null:
			return
		_selected = {"section": section, "idx": idx}
		refresh()
		return
	var from_section: StringName = _selected["section"]
	var from_idx: int = _selected["idx"]
	_selected.clear()
	if from_section != section or from_idx != idx:
		inventory.move_item(from_section, from_idx, section, idx)
	refresh()


## Moves an item between Hand and the first free Backpack slot (or vice versa).
func quick_move(section: StringName, idx: int) -> void:
	if inventory == null or not _valid_slot(section, idx):
		return
	if _slot_item(section, idx) == null:
		return
	var dst_section := &"pack" if section == &"hand" else &"hand"
	var dst_arr := inventory.pack_slots if dst_section == &"pack" else inventory.hand_slots
	var dst_idx := dst_arr.find(null)
	if dst_idx < 0:
		return
	_selected.clear()
	inventory.move_item(section, idx, dst_section, dst_idx)


## Selects the active material in the terrain pouch.
func click_material(mat_id: int) -> void:
	if inventory == null:
		return
	inventory.select_material(mat_id)


func _valid_slot(section: StringName, idx: int) -> bool:
	if inventory == null or idx < 0:
		return false
	if section == &"hand":
		return idx < inventory.hand_slots.size()
	if section == &"pack":
		return idx < inventory.pack_slots.size()
	return false


func _slot_item(section: StringName, idx: int) -> Variant:
	if not _valid_slot(section, idx):
		return null
	return inventory.hand_slots[idx] if section == &"hand" else inventory.pack_slots[idx]


func _is_selected(section: StringName, idx: int) -> bool:
	return not _selected.is_empty() and _selected["section"] == section and _selected["idx"] == idx


static func item_name(s: Variant) -> String:
	if s == null:
		return "-"
	if s is Dictionary:
		return "piece"
	if s is Object and not is_instance_valid(s):
		return "-"
	if s is Bucket:
		return "bucket (%s)" % s.contents if s.full else "bucket"
	return String(s.get_meta(&"device", s.name)).replace("_", " ")


static func material_def(mat_id: int) -> VoxelMaterialDef:
	var mat_set := Mat.set_()
	if mat_set != null and mat_id >= 0 and mat_id < mat_set.materials.size():
		return mat_set.materials[mat_id]
	return null


static func material_name(mat_id: int) -> String:
	var def := material_def(mat_id)
	if def != null and not def.name.is_empty():
		return def.name
	return "Material"


static func material_color(mat_id: int) -> Color:
	var def := material_def(mat_id)
	if def != null:
		return def.color_a
	return Color(0.75, 0.75, 0.75, 1.0)
