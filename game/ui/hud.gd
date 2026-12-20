extends CanvasLayer
## The local player's HUD: crosshair, reticle prompts, health bar, climb grip arc, exposure/hazard vignettes,
## and what the tank holds (rolling total, material mix bar, dominant state dots, relics, and pickup toasts).

const SHOWS := 0.3 ## a state above this gets its dot
const HOT := 100.0 ## degrees C: the temperature's own mark
const ROLL := 12.0 ## how fast the number catches up (1 / s)
const TOAST := 3.0 ## seconds a pickup is announced
const LOW_HEALTH := 25.0 ## HP threshold below which the health bar pulses red
const HEALTH_FLASH := 0.4 ## seconds of white flash on Dawn 100 HP restore
const HEALTH_OK_COLOR := Color(0.32, 0.88, 0.52)
const HEALTH_LOW_HIGH := Color(0.95, 0.20, 0.20)
const HEALTH_LOW_LOW := Color(0.75, 0.10, 0.10)
const DOTS := {
	&"temperature": "ff4030", &"fire_strength": "ff9a20", &"wetness": "3d8bff",
	&"oil": "8a7a30", &"frost": "a8ecff", &"charge": "ffe93d",
}

@export var player: Player

@onready var _prompts: ReticlePrompts = $ReticlePrompts
@onready var _readout: RichTextLabel = $Readout

var vignette: Vignette

var _materials := Mat.set_().materials
var _number := Label.new()
var _bar := HBoxContainer.new()
var _health_bar := ProgressBar.new()
var _health_fill := StyleBoxFlat.new()
var _grip_arc := GripArc.new()
var _relics := HBoxContainer.new()
var _toasts := VBoxContainer.new()
var _shown := 0.0 ## the number on screen, on its way to the tank's total
var _stacks := {} ## relic id -> stacks, as last drawn
var _last_health := Player.MAX_HEALTH
var _health_flash := 0.0
var _night_water_active := false
var _fire_active := false
var _shock_active := false


## BotW-style radial climb grip gauge beside the crosshair; visible only while climbing or refilling.
class GripArc extends Control:
	const COLOR_OK := Color(0.32, 0.94, 0.58, 0.95)
	const COLOR_LOW_A := Color(0.98, 0.22, 0.22, 0.95)
	const COLOR_LOW_B := Color(0.70, 0.08, 0.08, 0.95)

	var ratio := 1.0

	func _init() -> void:
		name = &"GripArc"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		offset_left = -56.0
		offset_top = -18.0
		offset_right = -20.0
		offset_bottom = 18.0
		visible = false

	func set_ratio(r: float) -> void:
		var clamped := clampf(r, 0.0, 1.0)
		if not is_equal_approx(ratio, clamped) or clamped <= 0.2:
			ratio = clamped
			queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 4.0
		draw_arc(center, radius, 0.0, TAU, 32, Color(0.06, 0.09, 0.12, 0.6), 4.0, true)
		if ratio <= 0.001:
			return
		var col := COLOR_OK
		if ratio <= 0.2:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015)
			col = COLOR_LOW_A.lerp(COLOR_LOW_B, pulse)
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, col, 4.0, true)


## Screen-edge vignette overlay driven by exposure and hazard states via shader uniforms.
class Vignette extends ColorRect:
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
	COLOR = vec4(out_col, clamp(max_w, 0.0, 0.9) * edge);
}"""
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


func _ready() -> void:
	_prompts.set_prompts([], false)
	vignette = Vignette.new()
	add_child(vignette)
	move_child(vignette, 0)

	_number.name = "TankNumber"
	_number.add_theme_font_size_override(&"font_size", 40)
	_number.add_theme_constant_override(&"outline_size", 6)
	_number.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_number.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_number.position = Vector2(16, -218)

	_bar.name = "MixBar"
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bar.position = Vector2(16, -164)
	_bar.custom_minimum_size = Vector2(300, 8)
	_bar.add_theme_constant_override(&"separation", 0)

	_setup_health_bar()

	_relics.name = "RelicRow"
	_relics.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_relics.position = Vector2(16, 16)
	_relics.add_theme_constant_override(&"separation", 14)

	_toasts.name = "Toasts"
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.position = Vector2(-150, 60)

	for n: Control in [_number, _bar, _health_bar, _grip_arc, _relics, _toasts]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(n)

	if player == null:
		return
	_last_health = player.health
	_health_bar.value = player.health
	_update_health_style(0.0)
	_update_grip()
	vignette.set_tint(&"hurt", 1.0 - player.health / Player.MAX_HEALTH)

	player.health_changed.connect(_on_health_changed)
	player.sprayer.changed.connect(_draw_bar)
	player.sprayer.relics.changed.connect(_draw_relics)
	for r: Relic in player.sprayer.relics.items: # already held: drawn, not announced
		_stacks[r.id()] = r.stacks
	_draw_bar()
	_draw_relics()


func _setup_health_bar() -> void:
	_health_bar.name = &"HealthBar"
	_health_bar.min_value = 0.0
	_health_bar.max_value = Player.MAX_HEALTH
	_health_bar.value = Player.MAX_HEALTH
	_health_bar.show_percentage = false
	_health_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_health_bar.position = Vector2(16, -150)
	_health_bar.custom_minimum_size = Vector2(300, 10)
	_health_bar.size = Vector2(300, 10)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.11, 0.14, 0.78)
	bg.set_corner_radius_all(3)
	_health_fill.bg_color = HEALTH_OK_COLOR
	_health_fill.set_corner_radius_all(3)
	_health_bar.add_theme_stylebox_override(&"background", bg)
	_health_bar.add_theme_stylebox_override(&"fill", _health_fill)


func _on_health_changed(h: float) -> void:
	if h >= Player.MAX_HEALTH and _last_health < Player.MAX_HEALTH:
		_health_flash = HEALTH_FLASH
	_last_health = h
	_health_bar.value = h
	_update_health_style(0.0)
	vignette.set_tint(&"hurt", 1.0 - h / Player.MAX_HEALTH)


func _update_health_style(dt: float) -> void:
	if _health_flash > 0.0:
		_health_flash = maxf(_health_flash - dt, 0.0)
		_health_fill.bg_color = HEALTH_OK_COLOR.lerp(Color.WHITE, _health_flash / HEALTH_FLASH)
	elif _health_bar.value < LOW_HEALTH:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.01)
		_health_fill.bg_color = HEALTH_LOW_HIGH.lerp(HEALTH_LOW_LOW, pulse)
	else:
		_health_fill.bg_color = HEALTH_OK_COLOR


func _update_grip() -> void:
	var show_arc := player.state != Player.DEAD and (player.state == Player.CLIMB or player.grip < Player.GRIP)
	_grip_arc.visible = show_arc
	if show_arc:
		_grip_arc.set_ratio(player.grip / Player.GRIP)


func _update_vignettes(dt: float) -> void:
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

	if player.chem == null:
		return
	_fire_active = _sync_chem_tint(&"fire", player.chem.burning, _fire_active)
	_shock_active = _sync_chem_tint(&"shock", player.chem.charged, _shock_active)
	if player.exposure != null:
		vignette.set_tint(&"cold", maxf(player.exposure.cold, player.chem.frozen))
		vignette.set_tint(&"heat", player.exposure.heat)


func _sync_chem_tint(kind: StringName, value: float, was_active: bool) -> bool:
	if value > 0.01:
		vignette.set_tint(kind, value)
		return true
	if was_active:
		vignette.set_tint(kind, 0.0)
	return false


## One segment per material held, as wide as its share of the tank.
func _draw_bar() -> void:
	for c in _bar.get_children():
		c.queue_free()
		_bar.remove_child(c)
	var tank := player.sprayer.tank
	for m: int in tank.held:
		var seg := ColorRect.new()
		var d: VoxelMaterialDef = _materials[m]
		seg.color = d.color_a.lerp(d.color_b, 0.5)
		seg.custom_minimum_size = Vector2(0, 8)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.size_flags_stretch_ratio = maxf(float(tank.amount_of(m)), 0.001)
		_bar.add_child(seg)


func _draw_relics() -> void:
	for c in _relics.get_children():
		c.queue_free()
		_relics.remove_child(c)
	var now := {}
	for r: Relic in player.sprayer.relics.items:
		var l := Label.new()
		l.text = r.title() if r.stacks == 1 else "%s \u00d7%d" % [r.title(), r.stacks]
		l.add_theme_color_override(&"font_color", Relics.TIER_COLOR.get(r.tier(), Color.WHITE))
		l.add_theme_color_override(&"font_outline_color", Color.BLACK)
		l.add_theme_constant_override(&"outline_size", 4)
		_relics.add_child(l)
		now[r.id()] = r.stacks
		if r.stacks > int(_stacks.get(r.id(), 0)):
			_toast(r)
	_stacks = now


func _toast(r: Relic) -> void:
	var l := Label.new()
	l.text = "%s\n%s" % [r.title(), r.blurb()]
	l.add_theme_color_override(&"font_color", Relics.TIER_COLOR.get(r.tier(), Color.WHITE))
	l.add_theme_color_override(&"font_outline_color", Color.BLACK)
	l.add_theme_constant_override(&"outline_size", 4)
	_toasts.add_child(l)
	get_tree().create_timer(TOAST).timeout.connect(l.queue_free)


func _process(dt: float) -> void:
	if player == null:
		return
	_health_bar.value = player.health
	_update_health_style(dt)
	_update_grip()
	_update_vignettes(dt)

	var tank := player.sprayer.tank
	var goal := float(tank.total())
	_shown = goal if absf(goal - _shown) < 0.5 else lerpf(_shown, goal, 1.0 - exp(-ROLL * dt))
	_number.text = Num.short(roundi(_shown))
	var text := "-"
	if not tank.empty():
		var m := tank.dominant()
		var state := tank.state_of(m)
		text = _materials[m].resource_name
		for f: StringName in DOTS:
			if float(state.get(f, 0.0)) > (HOT if f == &"temperature" else SHOWS):
				text += " [color=#%s]\u2022[/color]" % DOTS[f]
	if text != _readout.text:
		_readout.text = text
