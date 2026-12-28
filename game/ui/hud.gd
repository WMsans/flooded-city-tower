extends CanvasLayer
## Strict PEAK minimal HUD: a crosshair, compounding HealthBar, zero-number StorageBar with chemistry
## badges, relic chips/toasts, and screen-edge hazard vignettes. No tank numbers or material readout.

const SHOWS := 0.3 ## a material state above this lights its badge
const HOT := 100.0 ## degrees C: fire badge threshold
const TOAST := 3.0 ## seconds a pickup is announced
const TOAST_FADE := 0.25 ## seconds the pickup toast fades out
const LOW_HEALTH := 25.0 ## effective HP threshold below which the HealthBar turns low-health red
const STORAGE_WIDTH := 280.0
const STORAGE_HEIGHT := 20.0
const HEALTH_WIDTH := 280.0
const HEALTH_HEIGHT := 30.0
const SIPHON_BEAT_CD := 0.25 ## seconds between siphon feedback beats
const SPRAY_BEAT_CD := 0.25 ## seconds between spray feedback beats
const HURT_BEAT_CD := 0.28 ## seconds between hurt feedback beats
const CHEM_KINDS: Array[StringName] = [&"fire", &"wet", &"oil", &"frost", &"charge"]

@export var player: Player

var vignette: Vignette

var _materials := Mat.set_().materials
var _bar_stack: VBoxContainer
var _chem_row: HBoxContainer
var _storage_bar: Bar
var _health_bar: Bar
var _chem_badges := {}
var _relic_row: HFlowContainer
var _toasts: VBoxContainer
var _stacks := {} ## relic id -> stacks, as last drawn
var _last_health := Player.MAX_HEALTH
var _last_exposure := 0.0
var _last_tank_total := 0
var _health_sig := ""
var _storage_sig := ""
var _hurt_cd := 0.0
var _siphon_cd := 0.0
var _spray_cd := 0.0
var _night_water_active := false
var _fire_active := false
var _shock_active := false


## Screen-edge vignette overlay driven by exposure and hazard states via shader uniforms.
class Vignette extends ColorRect:
	const MAX_EDGE_ALPHA := 0.65
	const KINDS: Array[StringName] = [&"hurt", &"night_water", &"cold", &"heat", &"fire", &"shock"]

	var _tints := {}

	func _init() -> void:
		name = &"Vignette"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		var shader := Shader.new()
		shader.code = """shader_type canvas_item;
uniform float hurt = 0.0;
uniform float night_water = 0.0;
uniform float cold = 0.0;
uniform float heat = 0.0;
uniform float fire = 0.0;
uniform float shock = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5)) * 1.41;
	float edge = smoothstep(0.45, 1.0, d);
	float nw = night_water * (0.75 + 0.25 * sin(TIME * 4.0 + UV.x * 8.0));
	float ht = heat * (0.80 + 0.20 * sin(TIME * 6.0 + UV.y * 12.0));
	float fr = fire * (0.75 + 0.25 * sin(TIME * 14.0 + UV.x * 10.0));
	float sk = shock * (0.70 + 0.30 * sin(TIME * 24.0));
	vec3 rgb = vec3(0.55, 0.0, 0.0) * hurt
		+ vec3(0.08, 0.14, 0.38) * nw
		+ vec3(0.55, 0.85, 1.0) * cold
		+ vec3(0.95, 0.55, 0.18) * ht
		+ vec3(1.0, 0.38, 0.08) * fr
		+ vec3(0.35, 0.75, 1.0) * sk;
	float wsum = hurt + nw + cold + ht + fr + sk;
	float max_w = max(max(max(hurt, nw), max(cold, ht)), max(fr, sk));
	vec3 out_col = vec3(0.0);
	if (wsum > 0.0001) {
		out_col = rgb / wsum;
	}
	COLOR = vec4(out_col, clamp(max_w, 0.0, %.2f) * edge);
}""" % MAX_EDGE_ALPHA
		var m := ShaderMaterial.new()
		m.shader = shader
		material = m

	func set_tint(kind: StringName, amount: float) -> void:
		if not kind in KINDS:
			return
		var v := clampf(amount, 0.0, 1.0)
		_tints[kind] = v
		var mat := material as ShaderMaterial
		if mat:
			mat.set_shader_parameter(kind, v)

	func get_tint(kind: StringName) -> float:
		return float(_tints.get(kind, 0.0))


class Crosshair extends Control:
	func _init() -> void:
		name = &"Crosshair"
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 3.5, UiTheme.INK)
		draw_circle(c, 1.5, Color.WHITE)


class ChemBadge extends Control:
	var kind: StringName

	func _init(k: StringName) -> void:
		kind = k
		name = String(k)
		custom_minimum_size = Vector2(22, 22)
		size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c, r, UiTheme.INK)
		draw_circle(c, maxf(r - 3.0, 0.0), Color(UiTheme.TRACK, 0.95))
		UiTheme.draw_icon(self, kind, c, maxf(r * 1.3, 8.0), UiTheme.CHEM_COLORS.get(kind, Color.WHITE))


func _ready() -> void:
	_build_ui()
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


func _build_ui() -> void:
	vignette = Vignette.new()
	add_child(vignette)
	move_child(vignette, 0)

	var crosshair := Crosshair.new()
	add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bar_stack = VBoxContainer.new()
	_bar_stack.name = &"BarStack"
	_bar_stack.theme = UiTheme.theme()
	_bar_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bar_stack.offset_left = 24.0
	_bar_stack.offset_right = 24.0 + STORAGE_WIDTH
	_bar_stack.offset_top = -24.0
	_bar_stack.offset_bottom = -24.0
	_bar_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar_stack.add_theme_constant_override(&"separation", 6)
	add_child(_bar_stack)

	_chem_row = HBoxContainer.new()
	_chem_row.name = &"ChemRow"
	_chem_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chem_row.add_theme_constant_override(&"separation", 4)
	_bar_stack.add_child(_chem_row)
	for kind in CHEM_KINDS:
		var badge := ChemBadge.new(kind)
		_chem_badges[kind] = badge
		_chem_row.add_child(badge)

	_storage_bar = Bar.new()
	_storage_bar.name = &"StorageBar"
	_storage_bar.bar_height = STORAGE_HEIGHT
	_storage_bar.custom_minimum_size = Vector2(STORAGE_WIDTH, STORAGE_HEIGHT)
	_storage_bar.size = Vector2(STORAGE_WIDTH, STORAGE_HEIGHT)
	UiJuice.attach(_storage_bar)
	_bar_stack.add_child(_storage_bar)

	_health_bar = Bar.new()
	_health_bar.name = &"HealthBar"
	_health_bar.bar_height = HEALTH_HEIGHT
	_health_bar.custom_minimum_size = Vector2(HEALTH_WIDTH, HEALTH_HEIGHT)
	_health_bar.size = Vector2(HEALTH_WIDTH, HEALTH_HEIGHT)
	UiJuice.attach(_health_bar)
	_bar_stack.add_child(_health_bar)

	_relic_row = HFlowContainer.new()
	_relic_row.name = &"RelicRow"
	_relic_row.theme = UiTheme.theme()
	_relic_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relic_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_relic_row.offset_left = 24.0
	_relic_row.offset_top = 24.0
	_relic_row.custom_minimum_size = Vector2(420.0, 0.0)
	_relic_row.size = Vector2(420.0, 0.0)
	_relic_row.add_theme_constant_override(&"h_separation", 8)
	_relic_row.add_theme_constant_override(&"v_separation", 6)
	add_child(_relic_row)

	_toasts = VBoxContainer.new()
	_toasts.name = &"Toasts"
	_toasts.theme = UiTheme.theme()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.offset_left = -150.0
	_toasts.offset_right = 150.0
	_toasts.offset_top = 28.0
	_toasts.offset_bottom = 28.0
	_toasts.grow_vertical = Control.GROW_DIRECTION_END
	add_child(_toasts)


func _process(dt: float) -> void:
	if player == null:
		return
	_hurt_cd = maxf(_hurt_cd - dt, 0.0)
	_siphon_cd = maxf(_siphon_cd - dt, 0.0)
	_spray_cd = maxf(_spray_cd - dt, 0.0)
	_last_health = player.health
	_last_exposure = _exposure_sum()
	_update_health_bar()
	_update_vignettes(dt)
	_update_storage()
	_update_chem_row()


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
	var injury := clampf(player.injury() / Player.MAX_HEALTH, 0.0, 1.0)
	var frost := 0.0
	var scorch := 0.0
	if player.exposure != null:
		frost = clampf(player.exposure.cold, 0.0, 1.0)
		scorch = clampf(player.exposure.heat, 0.0, 1.0)
	var room := 1.0
	injury = minf(injury, room)
	room -= injury
	frost = minf(frost, room)
	room -= frost
	scorch = minf(scorch, room)
	room -= scorch
	var alive := maxf(room, 0.0)
	var low := player.effective_health() < LOW_HEALTH
	var alive_top := UiTheme.HEALTH_OK_TOP
	var alive_bot := UiTheme.HEALTH_OK_BOT
	if low:
		# 50 ms buckets limit updates while keeping the low-health red visibly pulsing.
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec() / 50) * 0.5)
		alive_top = UiTheme.HEALTH_LOW_TOP.lerp(UiTheme.HEALTH_LOW_BOT, pulse)
		alive_bot = UiTheme.HEALTH_LOW_BOT
	var sig := "%s|%.4f|%.4f|%.4f|%.4f" % [alive_top.to_html(), alive, injury, frost, scorch]
	if sig == _health_sig:
		return
	_health_sig = sig
	_health_bar.set_segments([
		{"id": &"alive", "fraction": alive, "color": alive_top, "color_bottom": alive_bot, "side": &"left"},
		{"id": &"injury", "fraction": injury, "color": UiTheme.INJURY_A, "color_bottom": UiTheme.INJURY_B,
			"side": &"right", "striped": true, "icon": &"injury"},
		{"id": &"frost", "fraction": frost, "color": UiTheme.FROST_TOP, "color_bottom": UiTheme.FROST_BOT,
			"side": &"right", "icon": &"frost"},
		{"id": &"scorch", "fraction": scorch, "color": UiTheme.SCORCH_TOP, "color_bottom": UiTheme.SCORCH_BOT,
			"side": &"right", "icon": &"scorch"},
	])


func _update_storage() -> void:
	if _storage_bar == null or player == null:
		return
	var tank := player.sprayer.tank
	var total := tank.total()
	var cap := int(tank.capacity)
	var ticks := clampi(3 + 2 * floori(log(maxf(float(cap) / float(Tank.BASE_CAPACITY), 1.0)) / log(2.0)), 3, 11)
	if _storage_bar.tick_count != ticks:
		_storage_bar.tick_count = ticks

	var mats: Array[int] = []
	for m: int in tank.held:
		mats.append(m)
	mats.sort_custom(func(a: int, b: int) -> bool:
		var aa := tank.amount_of(a)
		var bb := tank.amount_of(b)
		return aa > bb if aa != bb else a < b
	)
	var segments: Array[Dictionary] = []
	var sig_parts: Array[String] = []
	for m: int in mats:
		var amount := tank.amount_of(m)
		var frac := clampf(float(amount) / float(cap), 0.0, 1.0) if cap > 0 else 0.0
		var fallback: VoxelMaterialDef = _materials[m] if m >= 0 and m < _materials.size() else null
		var color := UiTheme.material_color(m, fallback)
		segments.append({
			"id": StringName("mat_%d" % m),
			"fraction": frac,
			"color": color,
			"color_bottom": color.darkened(0.18),
			"side": &"left",
		})
		sig_parts.append("%d:%d" % [m, amount])
	var sig := "%d|%s" % [cap, ",".join(sig_parts)]
	if sig != _storage_sig:
		_storage_sig = sig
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


func _update_chem_row() -> void:
	if _chem_row == null or player == null:
		return
	var tank := player.sprayer.tank
	var max_temp := -INF
	var max_fire := 0.0
	var max_wet := 0.0
	var max_oil := 0.0
	var max_frost := 0.0
	var max_charge := 0.0
	for m: int in tank.held:
		var s: Dictionary = tank.state_of(m)
		max_temp = maxf(max_temp, float(s.get(&"temperature", 20.0)))
		max_fire = maxf(max_fire, float(s.get(&"fire_strength", 0.0)))
		max_wet = maxf(max_wet, float(s.get(&"wetness", 0.0)))
		max_oil = maxf(max_oil, float(s.get(&"oil", 0.0)))
		max_frost = maxf(max_frost, float(s.get(&"frost", 0.0)))
		max_charge = maxf(max_charge, float(s.get(&"charge", 0.0)))
	_set_chem_badge(&"fire", max_temp > HOT or max_fire > SHOWS)
	_set_chem_badge(&"wet", max_wet > SHOWS)
	_set_chem_badge(&"oil", max_oil > SHOWS)
	_set_chem_badge(&"frost", max_frost > SHOWS)
	_set_chem_badge(&"charge", max_charge > SHOWS)


func _set_chem_badge(kind: StringName, on: bool) -> void:
	var badge := _chem_badges.get(kind) as Control
	if badge != null and badge.visible != on:
		badge.visible = on


func _update_vignettes(dt: float) -> void:
	if player == null or vignette == null:
		return
	var in_night_water := player.state == Player.SWIM and player.city != null \
		and player.city.flood != null and player.city.flood.harmful
	if in_night_water:
		vignette.set_tint(&"night_water", 0.75)
		_night_water_active = true
	elif _night_water_active:
		var next := move_toward(vignette.get_tint(&"night_water"), 0.0, 4.0 * dt)
		vignette.set_tint(&"night_water", next)
		if is_zero_approx(next):
			_night_water_active = false
	vignette.set_tint(&"hurt", clampf(player.injury() / Player.MAX_HEALTH, 0.0, 1.0))
	if player.exposure != null:
		var cold := player.exposure.cold
		if player.chem != null:
			cold = maxf(cold, player.chem.frozen)
		vignette.set_tint(&"cold", clampf(cold, 0.0, 1.0))
		vignette.set_tint(&"heat", clampf(player.exposure.heat, 0.0, 1.0))
	if player.chem != null:
		_fire_active = _sync_chem_tint(&"fire", player.chem.burning, _fire_active)
		_shock_active = _sync_chem_tint(&"shock", player.chem.charged, _shock_active)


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


func _make_chip(r: Relic) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override(&"panel", UiTheme.chip())
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 6)
	var dot := ColorRect.new()
	dot.color = r.color()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var label := Label.new()
	label.text = r.title() if r.stacks == 1 else "%s \u00d7%d" % [r.title(), r.stacks]
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	chip.add_child(row)
	return chip


func _spawn_toast(r: Relic) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", UiTheme.toast(r.color()))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Label.new()
	title.text = r.title()
	title.add_theme_color_override(&"font_color", r.color())
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)
	var blurb := Label.new()
	blurb.text = r.blurb()
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(blurb)
	panel.add_child(box)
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
