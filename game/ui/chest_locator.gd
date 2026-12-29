class_name ChestLocator
extends Control
## Contextual borderless PEAK Field-Guide BotW chest locator (visual only, no sound).
## Completely hidden when quiet; pops in smoothly via UiSpring and pulses with UiJuice / UiFeedback
## whenever the player moves or looks toward any unopened chest within 65 m, shifting to warm gold
## at pinpoint dig range (<= 8 m).

const DETECT_RANGE := 65.0 ## m max sensing radius for unopened chests
const PINPOINT_RANGE := 8.0 ## m close-range pinpoint dig state regardless of heading
const MOVE_SPEED_MIN := 0.6 ## m/s above which 3D velocity (walk/swim/climb) drives directional sensing
const ALIGN_THRESHOLD := 0.25 ## dot product minimum to register directional signal
const MIN_PERIOD := 0.38 ## s fastest directional beat interval
const MAX_PERIOD := 1.15 ## s slowest directional beat interval
const PINPOINT_PERIOD := 0.28 ## s rapid pinpoint beat interval
const ARC_POINTS := 16
const ARC_START := -PI * 0.76
const ARC_END := -PI * 0.24

var _show_spring := UiSpring.new(0.0)
var _active := false
var _pinpoint := false
var _strength := 0.0
var _arcs := 0
var _beat_cd := 0.0
var _beat_phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(68, 64)
	_show_spring.stiffness = 420.0
	_show_spring.damping = 28.0
	UiJuice.attach(self)
	visible = false


func step(dt: float, player: Player) -> void:
	var was_active := _active
	var was_pinpoint := _pinpoint
	_evaluate(player)

	_show_spring.rest = 1.0 if _active else 0.0
	if not UiTransitions.is_enabled(self):
		_show_spring.value = _show_spring.rest
		_show_spring.velocity = 0.0
	else:
		_show_spring.step(dt)

	var alpha := clampf(_show_spring.value, 0.0, 1.0)
	modulate.a = alpha
	visible = alpha > 0.01

	if _active:
		var period := PINPOINT_PERIOD if _pinpoint else lerpf(MAX_PERIOD, MIN_PERIOD, _strength)
		if not was_active or (_pinpoint and not was_pinpoint):
			_beat_cd = 0.0
		_beat_cd -= dt
		if _beat_cd <= 0.0:
			_beat_cd = period
			_beat_phase = 1.0
			UiFeedback.play(&"locator_ping", self, {
				"scale_kick": lerpf(0.08, 0.18, _strength),
				"rotation_kick_deg": lerpf(2.0, 5.5, _strength),
			})
	else:
		_beat_cd = 0.0

	_beat_phase = maxf(_beat_phase - dt * 3.2, 0.0)
	if visible:
		queue_redraw()


func _evaluate(player: Player) -> void:
	_active = false
	_pinpoint = false
	_strength = 0.0
	_arcs = 0
	if player == null or not player.active or player.state == Player.DEAD:
		return
	if player.city == null or player.city.pickups == null:
		return

	var origin := player.global_position + Vector3.UP * Player.CHEST
	var candidates := player.city.pickups.unopened_within(origin, DETECT_RANGE)
	if candidates.is_empty():
		return

	var heading: Vector3
	if player.velocity.length() > MOVE_SPEED_MIN:
		heading = player.velocity.normalized()
	elif player.camera != null:
		heading = -player.camera.global_basis.z.normalized()
	else:
		heading = -player.global_basis.z.normalized()

	var best_strength := 0.0
	var pinpoint := false
	for c: Dictionary in candidates:
		var dist := float(c.dist)
		if dist <= PINPOINT_RANGE:
			pinpoint = true
			best_strength = 1.0
			break
		var delta: Vector3 = (c.at as Vector3) - origin
		if delta.length_squared() < 1e-6:
			pinpoint = true
			best_strength = 1.0
			break
		var align := heading.dot(delta.normalized())
		if align < ALIGN_THRESHOLD:
			continue
		var dir_score := (align - ALIGN_THRESHOLD) / (1.0 - ALIGN_THRESHOLD)
		var dist_score := 1.0 - dist / DETECT_RANGE
		var s := clampf(dir_score * 0.65 + dist_score * 0.35, 0.0, 1.0)
		if s > best_strength:
			best_strength = s

	if pinpoint:
		_active = true
		_pinpoint = true
		_strength = 1.0
		_arcs = 3
	elif best_strength > 0.0:
		_active = true
		_strength = best_strength
		if best_strength >= 0.72:
			_arcs = 3
		elif best_strength >= 0.35:
			_arcs = 2
		else:
			_arcs = 1


func _draw() -> void:
	var show_t := clampf(_show_spring.value, 0.0, 1.0)
	if show_t <= 0.01:
		return
	var s := lerpf(0.65, 1.0, show_t)
	var cx := size.x * 0.5
	var chest_cy := size.y * 0.69
	var shadow := Color(0.0, 0.0, 0.0, 0.35)
	var shadow_off := Vector2(0.0, 2.2 * s)

	# 1. Chunky upward signal arcs above the chest silhouette.
	var arc_origin := Vector2(cx, chest_cy - 5.0 * s)
	var arc_width := 4.8 * s
	var beat_push := _beat_phase * 2.5 * s
	var arc_radii := [14.0, 22.0, 30.0]
	var arc_colors: Array[Color] = [UiTheme.GOLD, UiTheme.GOLD, UiTheme.ORANGE] if _pinpoint \
			else [UiTheme.CREAM, UiTheme.LIME, UiTheme.LIME_ACCENT]
	for i in mini(_arcs, 3):
		var r := float(arc_radii[i]) * s + beat_push * (0.6 + 0.25 * float(i))
		_draw_capped_arc(arc_origin + shadow_off, r, ARC_START, ARC_END, shadow, arc_width)
		_draw_capped_arc(arc_origin, r, ARC_START, ARC_END, arc_colors[i], arc_width)

	# 2. Chunky flat borderless chest glyph (lid + base + deep-teal clasp cutout).
	var fill := UiTheme.GOLD if _pinpoint else UiTheme.CREAM
	var lid_rect := Rect2(cx - 15.0 * s, chest_cy - 10.5 * s, 30.0 * s, 8.5 * s)
	var base_rect := Rect2(cx - 13.5 * s, chest_cy + 0.2 * s, 27.0 * s, 11.5 * s)
	var clasp_rect := Rect2(cx - 3.0 * s, chest_cy - 4.2 * s, 6.0 * s, 7.2 * s)

	_draw_rounded_rect(Rect2(lid_rect.position + shadow_off, lid_rect.size), shadow, 4.5 * s, 2.0 * s)
	_draw_rounded_rect(Rect2(base_rect.position + shadow_off, base_rect.size), shadow, 1.5 * s, 3.8 * s)
	_draw_rounded_rect(lid_rect, fill, 4.5 * s, 2.0 * s)
	_draw_rounded_rect(base_rect, fill, 1.5 * s, 3.8 * s)
	_draw_rounded_rect(clasp_rect, UiTheme.TEAL, 1.6 * s, 1.6 * s)


func _draw_capped_arc(center: Vector2, radius: float, from_a: float, to_a: float, color: Color, width: float) -> void:
	draw_arc(center, radius, from_a, to_a, ARC_POINTS, color, width, true)
	var cap_r := width * 0.5
	draw_circle(center + Vector2(cos(from_a), sin(from_a)) * radius, cap_r, color)
	draw_circle(center + Vector2(cos(to_a), sin(to_a)) * radius, cap_r, color)


func _draw_rounded_rect(rect: Rect2, color: Color, r_top: float, r_bot: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = roundi(r_top)
	box.corner_radius_top_right = roundi(r_top)
	box.corner_radius_bottom_left = roundi(r_bot)
	box.corner_radius_bottom_right = roundi(r_bot)
	draw_style_box(box, rect)
