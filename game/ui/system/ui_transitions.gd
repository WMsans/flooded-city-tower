class_name UiTransitions
## Shared gate and choreography helpers for screen/UI transitions.
## Under --headless, transitions default to off so synchronous headless tests stay deterministic;
## transition tests opt in via `force_enabled = true` and restore via `reset_for_tests()`.

const ENTER_DROP_PX := 40.0
const ENTER_SCALE := 0.86
const SCRIM_ALPHA := 0.90

static var force_enabled: Variant = null


static func is_enabled(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if force_enabled != null:
		return bool(force_enabled)
	return DisplayServer.get_name() != "headless"


static func reset_for_tests() -> void:
	force_enabled = null


## Drops a panel in from 40 px above its resting position, popping its scale 0.86 -> 1.0 and fading
## it in; an optional scrim fades its alpha 0 -> 0.90. With transitions off (headless), snaps the
## panel to its resting state and returns null.
static func tween_enter_panel(panel: Control, scrim: ColorRect = null, duration := 0.26) -> Tween:
	if not is_enabled(panel):
		panel.scale = Vector2.ONE
		panel.modulate.a = 1.0
		if scrim != null and is_instance_valid(scrim):
			scrim.color.a = SCRIM_ALPHA
		return null
	var rest := panel.position
	panel.pivot_offset = panel.size * 0.5
	panel.position = rest - Vector2(0.0, ENTER_DROP_PX)
	panel.scale = Vector2(ENTER_SCALE, ENTER_SCALE)
	panel.modulate.a = 0.0
	if scrim != null and is_instance_valid(scrim):
		scrim.color.a = 0.0
	var tween := panel.create_tween()
	tween.set_parallel(true)
	tween.tween_property(panel, ^"position", rest, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, ^"scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, ^"modulate:a", 1.0, duration * 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if scrim != null and is_instance_valid(scrim):
		tween.tween_property(scrim, ^"color:a", SCRIM_ALPHA, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tween
