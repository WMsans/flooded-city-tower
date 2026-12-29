class_name Crosshair
extends Control
## PEAK cream dot crosshair with a soft offset shadow and a contextual radial grip arc.

const ARC_RADIUS := 18.0
const ARC_WIDTH := 3.5
const ARC_POINTS := 36
const FADE_IN_TIME := 0.12
const FADE_OUT_TIME := 0.25
const LOW_GRIP := 0.35

var _grip_target := 1.0
var _grip_spring := UiSpring.new(1.0)
var _alpha := 0.0
var _climbing := false
var _clutch := false
var _slipping := false
var _slip_factor := 0.0
var _pulse_t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grip_spring.stiffness = 520.0
	_grip_spring.damping = 42.0


func set_grip_state(grip: float, climbing: bool, clutch: bool, slipping: bool, slip_factor: float) -> void:
	var next_grip := clampf(grip, 0.0, 1.0)
	var changed := not is_equal_approx(next_grip, _grip_target) or climbing != _climbing \
		or clutch != _clutch or slipping != _slipping or not is_equal_approx(slip_factor, _slip_factor)
	_grip_target = next_grip
	_grip_spring.rest = _grip_target
	_climbing = climbing
	_clutch = clutch
	_slipping = slipping
	_slip_factor = slip_factor
	if not UiTransitions.is_enabled(self):
		_grip_spring.value = _grip_target
		_grip_spring.velocity = 0.0
		_alpha = 1.0 if _should_show() else 0.0
	if visible and (changed or _alpha > 0.001 or _should_show()):
		queue_redraw()


func _process(dt: float) -> void:
	var target_alpha := 1.0 if _should_show() else 0.0
	var was_visible := _alpha > 0.001
	if target_alpha > _alpha:
		_alpha = minf(_alpha + dt / FADE_IN_TIME, target_alpha)
	else:
		_alpha = maxf(_alpha - dt / FADE_OUT_TIME, target_alpha)
	_grip_spring.step(dt)
	if _clutch or _slipping:
		_pulse_t += dt
	if _alpha > 0.001 or was_visible or target_alpha > 0.0:
		queue_redraw()


func _should_show() -> bool:
	return _climbing or _grip_target < 0.995 or _clutch


func _draw() -> void:
	var c := size * 0.5
	draw_circle(c + Vector2(0.0, 1.5), 5.5, Color(0, 0, 0, 0.35))
	draw_circle(c, 5.0, UiTheme.CREAM)
	if _alpha <= 0.001:
		return
	var center := c
	if _slipping or _clutch:
		center += Vector2(sin(_pulse_t * 48.0), cos(_pulse_t * 37.0)) * 1.6
	draw_arc(center, ARC_RADIUS, 0.0, TAU, ARC_POINTS, Color(UiTheme.INK, 0.72 * _alpha), ARC_WIDTH + 2.0, true)
	var grip := clampf(_grip_spring.value, 0.0, 1.0)
	if grip <= 0.001 and not _clutch:
		return
	var fill := UiTheme.LIME
	if _clutch:
		fill = UiTheme.HEALTH_LOW_TOP
	elif grip < LOW_GRIP:
		fill = UiTheme.GOLD
	if _slipping:
		fill = fill.lerp(UiTheme.CYAN, 0.55)
	if _clutch:
		var pulse := 0.5 + 0.5 * sin(_pulse_t * 18.0)
		fill = fill.lightened(0.25 * pulse)
		fill.a = clampf(_alpha * (0.55 + 0.45 * pulse), 0.0, 1.0)
	else:
		fill.a = _alpha
	var span := TAU * grip
	if _clutch:
		span = maxf(span, TAU * 0.08) # keep the pulsing red clutch signal visible at zero grip
	draw_arc(center, ARC_RADIUS, -PI * 0.5, -PI * 0.5 + span, ARC_POINTS, fill, ARC_WIDTH, true)
