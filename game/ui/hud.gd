extends CanvasLayer
## The local player's HUD: crosshair, radial tear ring, Nintendo-style reticle prompts (max 2),
## 2 hand slot labels, terrain pouch badge, and lightweight InventoryUI overlay.

@export var player: Player

@onready var _slots: HBoxContainer = $Slots
@onready var _pouch_label: Label = $PouchLabel
@onready var _prompts: ReticlePrompts = $ReticlePrompts
@onready var _tear_ring: TearRing = $TearRing
@onready var _inventory_ui: InventoryUI = $InventoryUI


func _ready() -> void:
	if player == null:
		return
	if player.inventory != null:
		player.inventory.changed.connect(_draw_inventory)
		_inventory_ui.inventory = player.inventory
	if player.interaction != null:
		player.interaction.inventory_toggled.connect(_on_inventory_toggled)
		_inventory_ui.visible = player.interaction.inventory_open
	_draw_inventory()


func _process(_dt: float) -> void:
	if player == null or player.interaction == null:
		return
	var holding: bool = player.hand != null and is_instance_valid(player.hand) and player.hand.is_holding()
	_prompts.set_prompts(player.interaction.prompts(), holding)
	_tear_ring.set_progress(player.interaction.tear_progress)


func _on_inventory_toggled(open: bool) -> void:
	_inventory_ui.visible = open
	if open:
		_inventory_ui.refresh()


func _draw_inventory() -> void:
	for c in _slots.get_children():
		_slots.remove_child(c)
		c.queue_free()
	if player == null or player.inventory == null:
		_pouch_label.text = "Pouch (0/%d)" % Inventory.POUCH_CAPACITY
		return
	var inv := player.inventory
	var held_slot := player.interaction.held_hand_slot() if player.interaction != null else -1
	var held_item := player.interaction.held_hand_item() if held_slot >= 0 else null
	for i in inv.hand_slots.size():
		var l := Label.new()
		var s: Variant = inv.hand_slots[i]
		if s == null and i == held_slot and held_item != null:
			s = held_item
		var label := InventoryUI.item_name(s)
		l.text = "[ %s ]" % label if i == inv.active_hand else "  %s  " % label
		l.add_theme_color_override(&"font_outline_color", Color.BLACK)
		l.add_theme_constant_override(&"outline_size", 4)
		_slots.add_child(l)
	var total := inv.pouch_total()
	if inv.selected_material >= 0 and int(inv.pouch.get(inv.selected_material, 0)) > 0:
		var mat_id := inv.selected_material
		_pouch_label.text = "%s ×%d (%d/%d)" % [
			InventoryUI.material_name(mat_id),
			int(inv.pouch[mat_id]),
			total,
			Inventory.POUCH_CAPACITY,
		]
	else:
		_pouch_label.text = "Pouch (%d/%d)" % [total, Inventory.POUCH_CAPACITY]
