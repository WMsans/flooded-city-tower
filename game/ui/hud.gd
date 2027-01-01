extends CanvasLayer
## Strict PEAK minimal HUD: a crosshair, compounding HealthBar, zero-number StorageBar with chemistry
## badges, relic chips/toasts, and screen-edge hazard vignettes. No tank numbers or material readout.

const SHOWS := 0.3 ## a material state above this lights its badge
const HOT := 100.0 ## degrees C: fire badge threshold
const TOAST := 3.0 ## seconds a pickup is announced
const TOAST_FADE := 0.25 ## seconds the pickup toast fades out
const LOW_HEALTH := 25.0 ## effective HP threshold below which the HealthBar turns low-health red
const SIPHON_BEAT_CD := 0.25 ## seconds between siphon feedback beats
const SPRAY_BEAT_CD := 0.25 ## seconds between spray feedback beats
const WOUND_EDGE := 0.2 ## most a lingering burn or shock tints the screen edge: full tint means it is happening now
const HURT_BEAT_CD := 0.28 ## seconds between hurt feedback beats

const RELIC_CHIP_SCENE := preload("res://game/ui/relic_chip.tscn")
const TOAST_SCENE := preload("res://game/ui/toast.tscn")

@export var player: Player

@onready var vignette: Vignette = $Vignette
@onready var _crosshair: Crosshair = $Crosshair
@onready var _bar_stack: VBoxContainer = $BarStack
@onready var _chem_row: HBoxContainer = $BarStack/ChemRow
@onready var _storage_bar: Bar = $BarStack/StorageBar
@onready var _health_bar: Bar = $BarStack/HealthBar
@onready var _relic_row: HFlowContainer = $RelicRow
@onready var _toasts: VBoxContainer = $Toasts
@onready var _locator: ChestLocator = $ChestLocator
@onready var _key_prompts: KeyPrompts = $KeyPrompts

var _materials := Mat.set_().materials
var _chem_badges := {}
var _stacks := {} ## relic id -> stacks, as last drawn
var _last_health := Player.MAX_HEALTH
var _last_exposure := 0.0
var _last_tank_total := 0
var _health_key := PackedInt64Array()
var _storage_key := PackedInt32Array()
var _chem_top := 0
var _chem_any := 0
var _slow_dt := 0.0
var _relic_removal := false
var _relic_clickable := false
var _hurt_cd := 0.0
var _siphon_cd := 0.0
var _spray_cd := 0.0
var _night_water_active := false
var _fire_active := false
var _shock_active := false


func _ready() -> void:
	add_to_group(&"hud")
	_storage_bar.highlight_tip = true
	_bar_stack.theme = UiTheme.theme()
	_relic_row.theme = UiTheme.theme()
	_toasts.theme = UiTheme.theme()
	for child in _chem_row.get_children():
		if child is ChemBadge:
			_chem_badges[(child as ChemBadge).kind] = child
	UiJuice.attach(_storage_bar)
	UiJuice.attach(_health_bar)
	_update_climb_arc()
	if player == null:
		return
	_last_health = player.health
	_last_exposure = _exposure_sum()
	_last_tank_total = player.sprayer.tank.total()
	for r: Relic in player.sprayer.relics.items: # already held: drawn, not announced
		_stacks[r.id()] = r.stacks
	_update_health_bar()
	_update_vignettes(0.0)
	_update_storage()
	_update_chem_row()
	_update_relics()

	player.health_changed.connect(_on_health_changed)
	player.dawn_healed.connect(_on_dawn_healed)
	player.sprayer.changed.connect(_on_sprayer_changed)
	player.sprayer.relics.changed.connect(_update_relics)


func _process(dt: float) -> void:
	if player == null:
		return
	_hurt_cd = maxf(_hurt_cd - dt, 0.0)
	_siphon_cd = maxf(_siphon_cd - dt, 0.0)
	_spray_cd = maxf(_spray_cd - dt, 0.0)
	_last_health = player.health
	_last_exposure = _exposure_sum()
	# Bars, badges and vignettes read steady state, not motion: a 20 Hz refresh is visually identical and
	# keeps their per-frame bookkeeping off the hot path.
	_slow_dt += dt
	if _slow_dt >= 0.05:
		var slow := _slow_dt
		_slow_dt = 0.0
		_update_health_bar()
		_update_vignettes(slow)
		_update_storage()
		_update_chem_row()
	_update_climb_arc()
	_sync_relic_clicks()
	if _locator != null:
		_locator.step(dt, player)
	if _key_prompts != null:
		_key_prompts.step(dt, player)


func _update_climb_arc() -> void:
	if _crosshair == null or player == null or player.climb == null:
		return
	var c := player.climb
	_crosshair.set_grip_state(c.grip, c.is_climbing(), c.in_clutch(), c.is_slipping(), c.slip_factor)


func _exposure_sum() -> float:
	if player == null or player.exposure == null:
		return 0.0
	return maxf(player.exposure.cold, 0.0) + maxf(player.exposure.heat, 0.0)


func _on_health_changed(h: float) -> void:
	var prev_h := _last_health
	_last_health = h
	_last_exposure = _exposure_sum()
	_update_health_bar()
	_update_vignettes(0.0)
	if h < prev_h:
		if _hurt_cd <= 0.0:
			UiFeedback.play(&"hurt", _health_bar)
			_hurt_cd = HURT_BEAT_CD
	elif h > prev_h:
		var juice := UiJuice.of(_health_bar)
		if juice != null:
			juice.juice_up(0.08, 0.0)


func _on_dawn_healed() -> void:
	UiFeedback.play(&"dawn_heal", _health_bar)


func _on_sprayer_changed() -> void:
	_update_storage()
	_update_chem_row()


func _update_health_bar() -> void:
	if _health_bar == null or player == null:
		return
	var segments: Array[Dictionary] = [{"id": &"alive", "side": &"left"}]
	var room := 1.0
	for lost: Array in _losses():
		var fraction := clampf(float(lost[1]), 0.0, room)
		room -= fraction
		segments.append({"id": lost[0], "fraction": fraction, "color": lost[2], "side": &"right", "icon": lost[3]})
	var alive := maxf(room, 0.0)
	var low := player.effective_health() < LOW_HEALTH
	var alive_color := UiTheme.HEALTH_OK_TOP
	if low:
		# 50 ms buckets limit updates while keeping the low-health red visibly pulsing.
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec() / 50) * 0.5)
		alive_color = UiTheme.HEALTH_LOW_TOP.lerp(UiTheme.HEALTH_LOW_BOT, pulse)
	segments[0]["fraction"] = alive
	segments[0]["color"] = alive_color
	var key := PackedInt64Array([alive_color.to_rgba32()])
	for seg in segments:
		key.append(int(round(float(seg["fraction"]) * 10000.0)))
	if key == _health_key:
		return
	_health_key = key
	_health_bar.set_segments(segments)


## What eats into the health bar, in order: [segment id, fraction of the bar, color, icon].
func _losses() -> Array[Array]:
	var cold := player.exposure.cold if player.exposure != null else 0.0
	var heat := player.exposure.heat if player.exposure != null else 0.0
	return [
		[&"injury", _wound(Wounds.FALL), UiTheme.INJURY_A, &"injury"],
		[&"bruise", _wound(Wounds.BRUISE), UiTheme.BRUISE, &"bruise"],
		[&"poison", _wound(Wounds.POISON), UiTheme.POISON, &"poison"],
		[&"burn", _wound(Wounds.BURN), UiTheme.BURN, &"fire"],
		[&"scorch", heat, UiTheme.SCORCH_TOP, &"scorch"],
		[&"frost", _wound(Wounds.FROST) + cold, UiTheme.FROST_TOP, &"frost"],
		[&"flood", _wound(Wounds.FLOOD), UiTheme.FLOOD, &"flood"],
		[&"shock", _wound(Wounds.SHOCK), UiTheme.SHOCK, &"charge"],
	]


## A wound type as a fraction of full health.
func _wound(type: int) -> float:
	return clampf(player.wounds.of(type) / Player.MAX_HEALTH, 0.0, 1.0)


func _update_storage() -> void:
	if _storage_bar == null or player == null:
		return
	var tank := player.sprayer.tank
	var total := tank.total()
	var cap := int(tank.capacity)
	var ticks := clampi(3 + 2 * floori(log(maxf(float(cap) / float(Tank.BASE_CAPACITY), 1.0)) / log(2.0)), 3, 11)
	if _storage_bar.tick_count != ticks:
		_storage_bar.tick_count = ticks

	var layers := tank.stack_layers()
	var key := PackedInt32Array([cap, layers.size()])
	for i in layers.size():
		var layer: Dictionary = layers[i]
		key.append(int(layer.material))
		key.append(int(layer.amount))
	if key != _storage_key:
		_storage_key = key
		var segments: Array[Dictionary] = []
		for i in layers.size():
			var layer: Dictionary = layers[i]
			var m := int(layer.material)
			var amount := int(layer.amount)
			if amount <= 0:
				continue
			var frac := clampf(float(amount) / float(cap), 0.0, 1.0) if cap > 0 else 0.0
			var fallback: VoxelMaterialDef = _materials[m] if m >= 0 and m < _materials.size() else null
			segments.append({
				"id": StringName("layer_%d_%d" % [i, m]),
				"fraction": frac,
				"color": UiTheme.material_color(m, fallback),
				"side": &"left",
			})
		_storage_bar.set_segments(segments)

	if total > _last_tank_total:
		if _siphon_cd <= 0.0:
			UiFeedback.play(&"siphon", _storage_bar)
			_siphon_cd = SIPHON_BEAT_CD
	elif total < _last_tank_total:
		if _spray_cd <= 0.0:
			UiFeedback.play(&"spray", _storage_bar)
			_spray_cd = SPRAY_BEAT_CD
	_last_tank_total = total


const CHEM_ORDER: Array[StringName] = [&"fire", &"wet", &"oil", &"frost", &"charge"]


func _update_chem_row() -> void:
	if _chem_row == null or player == null:
		return
	var tank := player.sprayer.tank
	var layers := tank.stack_layers()
	var top_mask := _chem_mask(tank.top_layer().get("state", {}))
	var any_mask := top_mask
	for layer: Dictionary in layers:
		any_mask |= _chem_mask(layer.get("state", {}))
	if (any_mask | (top_mask << 8)) == (_chem_any | (_chem_top << 8)):
		return
	_chem_any = any_mask
	_chem_top = top_mask
	for i in CHEM_ORDER.size():
		var badge := _chem_badges.get(CHEM_ORDER[i]) as Control
		if badge == null:
			continue
		var bit := 1 << i
		var on := (any_mask & bit) != 0
		if badge.visible != on:
			badge.visible = on
		badge.modulate.a = 1.0 if (top_mask & bit) != 0 else 0.40


static func _chem_mask(s: Dictionary) -> int:
	var mask := 0
	if float(s.get(&"temperature", 20.0)) > HOT or float(s.get(&"fire_strength", 0.0)) > SHOWS:
		mask |= 1
	if float(s.get(&"wetness", 0.0)) > SHOWS:
		mask |= 2
	if float(s.get(&"oil", 0.0)) > SHOWS:
		mask |= 4
	if float(s.get(&"frost", 0.0)) > SHOWS:
		mask |= 8
	if float(s.get(&"charge", 0.0)) > SHOWS:
		mask |= 16
	return mask


func _update_vignettes(dt: float) -> void:
	if player == null or vignette == null:
		return
	var in_night_water := player.state == Player.SWIM and player.city != null \
		and player.city.flood != null and player.city.flood.harmful
	if in_night_water:
		vignette.set_tint(&"night_water", 0.75)
		_night_water_active = true
	elif _night_water_active:
		var next := move_toward(vignette.get_tint(&"night_water"), _wound(Wounds.FLOOD), 4.0 * dt)
		vignette.set_tint(&"night_water", next)
		if is_zero_approx(next):
			_night_water_active = false
	vignette.set_tint(&"hurt", _wound(Wounds.FALL) + _wound(Wounds.POISON) + _wound(Wounds.BRUISE))
	if player.exposure != null:
		var cold := maxf(player.exposure.cold, _wound(Wounds.FROST))
		if player.chem != null:
			cold = maxf(cold, player.chem.frozen)
		vignette.set_tint(&"cold", pow(clampf(cold, 0.0, 1.0), 0.7))
		vignette.set_tint(&"heat", pow(clampf(player.exposure.heat, 0.0, 1.0), 0.7))
	if player.chem != null:
		_fire_active = _sync_chem_tint(&"fire", maxf(player.chem.burning, minf(_wound(Wounds.BURN), WOUND_EDGE)), _fire_active)
		_shock_active = _sync_chem_tint(&"shock", maxf(player.chem.charged, minf(_wound(Wounds.SHOCK), WOUND_EDGE)), _shock_active)


func _sync_chem_tint(kind: StringName, value: float, was_active: bool) -> bool:
	if value > 0.01:
		vignette.set_tint(kind, clampf(value, 0.0, 1.0))
		return true
	if was_active:
		vignette.set_tint(kind, 0.0)
	return false


func _update_relics() -> void:
	if _relic_row == null or player == null:
		return
	for c in _relic_row.get_children():
		_relic_row.remove_child(c)
		c.queue_free()
	var now := {}
	for r: Relic in player.sprayer.relics.items:
		_relic_row.add_child(_make_chip(r))
		now[r.id()] = r.stacks
		if r.stacks > int(_stacks.get(r.id(), 0)):
			_spawn_toast(r)
	_stacks = now


func _make_chip(r: Relic) -> RelicChip:
	var chip: RelicChip = RELIC_CHIP_SCENE.instantiate()
	chip.setup(r)
	chip.set_removable(_relic_clickable)
	chip.remove_requested.connect(_on_relic_remove_requested)
	return chip


## Creative mode turns on dropping a held relic by clicking its chip while the mouse is free.
func set_relic_removal(on: bool) -> void:
	_relic_removal = on
	_sync_relic_clicks()


func _sync_relic_clicks() -> void:
	var clickable := _relic_removal and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if clickable == _relic_clickable:
		return
	_relic_clickable = clickable
	for c in _relic_row.get_children():
		if c is RelicChip:
			(c as RelicChip).set_removable(_relic_clickable)


func _on_relic_remove_requested(r: Relic) -> void:
	if not _relic_clickable or player == null or r == null:
		return
	player.sprayer.relics.remove(r.id())


func _spawn_toast(r: Relic) -> void:
	var panel: RelicToast = TOAST_SCENE.instantiate()
	panel.setup(r)
	_toasts.add_child(panel)
	UiJuice.attach(panel)
	UiFeedback.play(&"relic_pickup", panel)
	_expire_toast(panel)


func _expire_toast(panel: PanelContainer) -> void:
	await get_tree().create_timer(TOAST).timeout
	if not is_instance_valid(panel):
		return
	if UiTransitions.is_enabled(panel):
		var tween := panel.create_tween()
		tween.tween_property(panel, ^"modulate:a", 0.0, TOAST_FADE)
		await tween.finished
	if is_instance_valid(panel):
		panel.queue_free()
