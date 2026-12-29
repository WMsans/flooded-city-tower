class_name Pickup
extends Area3D
## One relic chest lying in the city (visible or buried inside diggable SDF terrain):
## CLOSED -> press [E] once uncovered to spring the lid open and pop out the relic emblem + Title/Blurb;
## OPEN   -> press [E] again to claim (or walk away to leave a Chaotic bargain);
## EMPTY  -> stays open in the world as a looted prop, ignored by interact/magnets/locator.

enum State { CLOSED, OPEN, EMPTY }

const CHEST_COLLISION_LAYER := 8 ## layer 4 (bit 8): solid to Player only; never blocks layer-1 siphon/spray/climb
const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const WALL_RADIUS := 0.38 ## horizontal clearance radius when sliding under magnetic pull
const FLOOR_CLEARANCE := 0.02 ## flush resting clearance on top of ground
const GRAVITY := 24.0 ## m/s^2 fall acceleration when unsupported
const COVER_CHECK_INTERVAL := 0.15 ## s between voxel lid-clearance checks for buried chests
const LOOK_RANGE := 6.0 ## m from the local camera the label appears
const LOOK_ANGLE := deg_to_rad(18.0) ## aiming cone around the local camera
const PROMPT_RANGE := 2.6 ## m the [E] prompt is shown
const CLOSED_LABEL_HEIGHT := 1.25 ## m above chest base for "[E] Open"
const OPEN_LABEL_HEIGHT := 1.95 ## m above chest base for relic Title + Blurb
const LID_SPRING_K := 260.0
const LID_SPRING_D := 16.0

var what: StringName = &"relic"
var value: Variant ## the relic's id
var pull := Vector3.ZERO ## m/s^2 acceleration applied this physics frame by magnets
var buried := false
var plan_idx := -1
var chest_yaw := 0.0
var chest_tilt := Vector2.ZERO
var city: CityWorld
var state: State = State.CLOSED

var _velocity := Vector3.ZERO
var _covered := false
var _uncovered := false
var _cover_clock := 0.0
var _label: Label3D
var _pose: Node3D
var _lid_hinge: Node3D
var _lock: Node3D
var _loot: Node3D
var _emblem: Node3D
var _glint: GPUParticles3D
var _solid_shape: CollisionShape3D
var _lid_angle := 0.0
var _lid_vel := 0.0
var _lid_target := 0.0
var _open_angle := ChestVisual.OPEN_ANGLE
var _emblem_rest_y := 0.45
var _emblem_pop_y := 1.15
var _emblem_progress := 0.0
var _clock := 0.0
var _title := ""
var _blurb := ""
var _color := Color.WHITE


func _ready() -> void:
	add_to_group(&"pickup")
	var relic := Relics.make(value)
	_color = relic.color() if relic != null else Color.WHITE
	if relic != null:
		_title = relic.title()
		_blurb = relic.blurb()

	_pose = Node3D.new()
	_pose.name = &"Pose"
	_pose.rotation = Vector3(chest_tilt.x, chest_yaw, chest_tilt.y)
	add_child(_pose)

	var built := ChestVisual.build(relic, false)
	var visual_root: Node3D = built.root
	_pose.add_child(visual_root)
	_lid_hinge = built.lid_hinge
	_lock = built.lock
	_loot = built.loot
	_emblem = built.emblem
	_glint = built.glint
	_open_angle = float(built.open_angle)
	_emblem_rest_y = float(built.emblem_rest_y)
	_emblem_pop_y = float(built.emblem_pop_y)
	if _emblem != null:
		# Keep the popped relic emblem strictly upright even when the chest sits tilted in sand/rubble.
		_emblem.get_parent().remove_child(_emblem)
		add_child(_emblem)

	var solid_body := StaticBody3D.new()
	solid_body.name = &"SolidBody"
	solid_body.collision_layer = CHEST_COLLISION_LAYER
	solid_body.collision_mask = 0
	_solid_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	var col_size: Vector3 = built.get("collider_size", Vector3(0.95, 0.72, 0.65))
	box.size = col_size
	_solid_shape.shape = box
	_solid_shape.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	solid_body.add_child(_solid_shape)
	_pose.add_child(solid_body)

	_label = Label3D.new()
	_label.font = UiTheme.font()
	_label.modulate = _color
	_label.outline_modulate = Color.BLACK
	_label.outline_size = 8
	_label.font_size = 38
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position.y = CLOSED_LABEL_HEIGHT
	_label.visible = false
	add_child(_label)

	_update_covered()


func is_covered() -> bool:
	return _covered


func can_interact() -> bool:
	return state == State.OPEN or (state == State.CLOSED and not _covered)


## Two-step chest flow: CLOSED (uncovered) -> OPEN (lid springs open, relic pops up); OPEN -> claims relic & stays EMPTY.
func interact(p: Player) -> void:
	if state == State.CLOSED:
		if _covered:
			return
		_open_chest()
	elif state == State.OPEN:
		take(p)


func _open_chest() -> void:
	state = State.OPEN
	_lid_target = _open_angle
	_emblem_progress = 0.0
	if _lock != null:
		_lock.visible = false
	if _loot != null:
		_loot.visible = true
	if _emblem != null:
		_emblem.visible = true
		_emblem.position = Vector3(0.0, _emblem_rest_y, 0.0)
	if _glint != null:
		_glint.emitting = false
	if city != null and city.pickups != null and plan_idx >= 0:
		city.pickups.mark_opened(plan_idx)


## Gives `p` what this holds, hides the floating relic, and leaves the opened chest in the world.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	state = State.EMPTY
	if _emblem != null:
		_emblem.visible = false
	if _label != null:
		_label.visible = false
	if _glint != null:
		_glint.emitting = false
	remove_from_group(&"pickup")


func _update_covered() -> void:
	if not buried or state != State.CLOSED or city == null or city.world == null:
		_set_covered(false)
		return
	var base := global_position
	var top_solid := city.world.get_density(base + Vector3(0.0, 0.95, 0.0)) >= 0.5
	if _uncovered:
		# Once dug free, never re-lock from side walls or ledges; only re-cover if voxels are sprayed directly over the lid.
		_set_covered(top_solid and city.world.get_density(base + Vector3(0.0, 0.65, 0.0)) >= 0.5)
		return
	var upper_solid := 0
	for offset: Vector3 in [
		Vector3(0.0, 0.65, 0.0),
		Vector3(0.40, 0.60, 0.0),
		Vector3(-0.40, 0.60, 0.0),
		Vector3(0.0, 0.60, 0.40),
		Vector3(0.0, 0.60, -0.40),
	]:
		if city.world.get_density(base + offset) >= 0.5:
			upper_solid += 1
	var now_covered := top_solid or upper_solid >= 2
	if not now_covered:
		_uncovered = true
	_set_covered(now_covered)


func _set_covered(v: bool) -> void:
	_covered = v
	if _solid_shape != null:
		_solid_shape.disabled = _covered
	if _glint != null:
		_glint.emitting = (not _covered and state == State.CLOSED)


func _supported() -> bool:
	var world3d := get_world_3d()
	if world3d == null or world3d.direct_space_state == null:
		return true
	var from := global_position + Vector3.UP * 0.25
	var to := global_position - Vector3.UP * 0.18
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return not world3d.direct_space_state.intersect_ray(q).is_empty()


func _update_label() -> void:
	if _label == null:
		return
	if state == State.EMPTY or (state == State.CLOSED and _covered):
		_label.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_label.visible = false
		return
	var from := cam.global_position
	var target_h := 0.55 if state == State.CLOSED else _emblem_pop_y
	var to := global_position + Vector3.UP * target_h
	var distance := from.distance_to(to)
	var max_dist := PROMPT_RANGE if state == State.CLOSED else LOOK_RANGE
	if distance > max_dist:
		_label.visible = false
		return
	var forward := -cam.global_transform.basis.z.normalized()
	var dir := (to - from) / distance if distance > 0.001 else forward
	var angle := acos(clampf(forward.dot(dir), -1.0, 1.0))
	if angle > LOOK_ANGLE:
		_label.visible = false
		return
	if state == State.CLOSED:
		_label.modulate = UiTheme.CREAM
		_label.position.y = CLOSED_LABEL_HEIGHT
		if _label.text != "[E] Open":
			_label.text = "[E] Open"
	else:
		_label.modulate = _color
		_label.position.y = OPEN_LABEL_HEIGHT
		var text := "%s\n%s" % [_title, _blurb]
		if distance <= PROMPT_RANGE:
			text += "  [E]"
		if _label.text != text:
			_label.text = text
	_label.visible = true


func _process(dt: float) -> void:
	_clock += dt
	if _lid_hinge != null and (absf(_lid_angle - _lid_target) > 0.002 or absf(_lid_vel) > 0.002):
		var step_dt := minf(dt, 0.05)
		var acc := (_lid_target - _lid_angle) * LID_SPRING_K - _lid_vel * LID_SPRING_D
		_lid_vel += acc * step_dt
		_lid_angle += _lid_vel * step_dt
		_lid_hinge.rotation.x = _lid_angle
	if state == State.OPEN and _emblem != null and _emblem.visible:
		_emblem_progress = minf(_emblem_progress + dt * 3.4, 1.0)
		var ease_out := 1.0 - pow(1.0 - _emblem_progress, 3.0)
		var base_y := lerpf(_emblem_rest_y, _emblem_pop_y, ease_out)
		_emblem.position.y = base_y + sin(_clock * 2.1) * 0.07 * ease_out
		_emblem.rotation.y += dt * 1.1


func _physics_process(dt: float) -> void:
	if buried and state == State.CLOSED:
		_cover_clock += dt
		if _cover_clock >= COVER_CHECK_INTERVAL:
			_cover_clock = 0.0
			_update_covered()
	_update_label()
	if _covered:
		pull = Vector3.ZERO
		_velocity = Vector3.ZERO
		return
	var on_ground := _supported()
	if not on_ground:
		_velocity.y -= GRAVITY * dt
	if pull == Vector3.ZERO and _velocity == Vector3.ZERO:
		return
	_velocity += pull * dt
	pull = Vector3.ZERO
	_velocity *= exp(-PULL_DAMP * dt)
	var speed := _velocity.length()
	if speed > MAX_PULL_SPEED:
		_velocity = _velocity / speed * MAX_PULL_SPEED
		speed = MAX_PULL_SPEED
	if speed < 0.01:
		_velocity = Vector3.ZERO
		return
	var step := _velocity * dt
	if step.length_squared() < 1e-10:
		return
	var world3d := get_world_3d()
	if world3d == null:
		global_position += step
		return
	var space := world3d.direct_space_state
	var pos := global_position
	var rem := step
	for _pass in 2:
		if rem.length_squared() < 1e-10:
			break
		var dir := rem.normalized()
		var clear_r := FLOOR_CLEARANCE if dir.y < -0.7 else WALL_RADIUS
		var origin := pos + Vector3.UP * 0.25
		var q := PhysicsRayQueryParameters3D.create(origin, origin + rem + dir * clear_r, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			pos += rem
			break
		var n := (hit.normal as Vector3).normalized()
		var hit_pos := (hit.position as Vector3) - Vector3.UP * 0.25
		var into_step := rem.dot(n)
		if into_step < 0.0:
			var perp := (pos - hit_pos).dot(n)
			var frac := clampf(maxf(perp - clear_r, 0.0) / -into_step, 0.0, 1.0)
			pos += rem * frac
			rem = rem * (1.0 - frac)
			var post_perp := (pos - hit_pos).dot(n)
			if post_perp < clear_r:
				pos += n * (clear_r - post_perp)
			rem -= n * rem.dot(n)
		else:
			pos += rem
			rem = Vector3.ZERO
		var into := _velocity.dot(n)
		if into < 0.0:
			_velocity -= n * into
	global_position = pos
