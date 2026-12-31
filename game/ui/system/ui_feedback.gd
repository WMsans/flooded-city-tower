class_name UiFeedback
## The one entry point for a PEAK UI feedback beat: UiFeedback.play(&"hurt", bar).
## Self-contained (no autoload): profiles are data under res://game/ui/system/profiles/, cached for
## the life of the process. Nothing here writes game state: a beat is motion and flash only.

const KINDS: Array[StringName] = [
	&"hurt", &"dawn_heal", &"siphon", &"spray", &"relic_pickup", &"hover", &"activate", &"locator_ping", &"prompt_pop",
]
const PROFILE_DIR := "res://game/ui/system/profiles/"
const BUTTON_PRESS_SCALE := 0.94

## Seeded by tests so the randomised rotation sign is reproducible.
static var rng := RandomNumberGenerator.new()
# shortcut: profiles are cached for the life of the run; a .tres edited while the game runs needs a
# restart. Fine while these are tuning values.
static var _profiles: Dictionary = {}


static func profile(kind: StringName) -> UiFeedbackProfile:
	if _profiles.has(kind):
		return _profiles[kind] as UiFeedbackProfile
	var found: UiFeedbackProfile = null
	if KINDS.has(kind):
		found = load(PROFILE_DIR + "%s.tres" % kind) as UiFeedbackProfile
	_profiles[kind] = found
	return found


static func play(kind: StringName, target, overrides := {}) -> void:
	# `target` is deliberately untyped: GDScript rejects a freed reference at a parameter typed
	# CanvasItem/Node before this body runs, and a beat fired at a node that died this frame must be
	# skipped, not raise. Callers pass a CanvasItem.
	if not is_instance_valid(target):
		return
	var beat := profile(kind)
	if beat == null:
		return
	var scale_kick := float(overrides.get("scale_kick", beat.scale_kick))
	var rotation_kick_deg := float(overrides.get("rotation_kick_deg", beat.rotation_kick_deg))
	var flash_color: Color = overrides.get("flash_color", beat.flash_color)
	var flash_duration := float(overrides.get("flash_duration", beat.flash_duration))
	var node := target as Node
	if node != null:
		var juice := UiJuice.of(node)
		if juice != null:
			var rotation_kick := deg_to_rad(rotation_kick_deg)
			if rng.randf() < 0.5:
				rotation_kick = -rotation_kick
			juice.juice_up(scale_kick, rotation_kick)
	if flash_duration > 0.0 and target.has_method(&"flash"):
		target.flash(flash_color, flash_duration)


static func _on_button_down(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	var juice := UiJuice.of(button)
	if juice != null:
		juice.scale_spring.rest = BUTTON_PRESS_SCALE


static func _on_button_up(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	var juice := UiJuice.of(button)
	if juice != null:
		juice.scale_spring.rest = 1.0


## Gives a button tactile press/hover/activate feel: a Juice child plus spring rest shifts on
## button_down/button_up. Idempotent: a repeated call keeps one Juice and one connection per signal.
static func attach_button(button: BaseButton) -> void:
	UiJuice.attach(button)
	var activate := UiFeedback.play.bind(&"activate", button)
	if not button.pressed.is_connected(activate):
		button.pressed.connect(activate)
	var hover := UiFeedback.play.bind(&"hover", button)
	if not button.mouse_entered.is_connected(hover):
		button.mouse_entered.connect(hover)
	var down := UiFeedback._on_button_down.bind(button)
	if not button.button_down.is_connected(down):
		button.button_down.connect(down)
	var up := UiFeedback._on_button_up.bind(button)
	if not button.button_up.is_connected(up):
		button.button_up.connect(up)
