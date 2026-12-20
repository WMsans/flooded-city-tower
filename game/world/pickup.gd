class_name Pickup
extends Area3D
## One relic lying in the city, for whoever takes it first: a tall thin wisp in its tier's colour, with a look-at
## label showing its title and blurb, and an [E] prompt at arm's length.

const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const RADIUS := 0.25 ## visual and collision clearance radius
const GRAVITY := 24.0 ## m/s^2 fall acceleration when unsupported
const SUPPORT_REACH := RADIUS + 0.08 ## how far down a pickup looks for ground under it
const WISP_RADIUS := 0.08 ## m
const WISP_HEIGHT := 6.0 ## m
const WISP_RANGE := 90.0 ## m the wisp stays visible across the water
const LOOK_RANGE := 6.0 ## m from the local camera the label appears
const LOOK_ANGLE := deg_to_rad(15.0) ## aiming cone around the local camera
const PROMPT_RANGE := 2.5 ## m the [E] prompt is appended
const LABEL_HEIGHT := 2.0 ## m above the pickup

var what: StringName = &"relic"
var value: Variant ## the relic's id
var pull := Vector3.ZERO ## m/s^2 acceleration applied this physics frame by magnets

var _velocity := Vector3.ZERO
var _label: Label3D
var _title := ""
var _blurb := ""


func _ready() -> void:
	add_to_group(&"pickup")
	var relic := Relics.make(value)
	var color: Color = Relics.TIER_COLOR.get(relic.tier(), Color.WHITE) if relic != null else Color.WHITE
	if relic != null:
		_title = relic.title()
		_blurb = relic.blurb()
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = WISP_RADIUS
	cylinder.bottom_radius = WISP_RADIUS
	cylinder.height = WISP_HEIGHT
	mesh.mesh = cylinder
	mesh.position.y = WISP_HEIGHT * 0.5
	mesh.visibility_range_end = WISP_RANGE
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.emission_enabled = true # read at night and in the shade
	look.emission = color
	mesh.material_override = look
	add_child(mesh)
	_label = Label3D.new()
	_label.text = "%s\n%s" % [_title, _blurb]
	_label.modulate = color
	_label.outline_modulate = Color.BLACK
	_label.outline_size = 8
	_label.font_size = 40
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position.y = LABEL_HEIGHT
	_label.visible = false
	add_child(_label)


func _supported() -> bool:
	var world3d := get_world_3d()
	if world3d == null or world3d.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * SUPPORT_REACH, 1)
	return not world3d.direct_space_state.intersect_ray(q).is_empty()


func _update_label() -> void:
	if _label == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_label.visible = false
		return
	var from := cam.global_position
	var to := global_position + Vector3.UP * clampf(from.y - global_position.y, 0.0, WISP_HEIGHT)
	var distance := from.distance_to(to)
	if distance > LOOK_RANGE:
		_label.visible = false
		return
	var forward := -cam.global_transform.basis.z.normalized()
	var dir := (to - from) / distance if distance > 0.001 else forward
	var angle := acos(clampf(forward.dot(dir), -1.0, 1.0))
	if angle > LOOK_ANGLE:
		_label.visible = false
		return
	var text := "%s\n%s" % [_title, _blurb]
	if distance <= PROMPT_RANGE:
		text += "  [E]"
	if _label.text != text:
		_label.text = text
	_label.visible = true


func _physics_process(dt: float) -> void:
	_update_label()
	if not _supported():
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
		var q := PhysicsRayQueryParameters3D.create(pos, pos + rem + dir * RADIUS, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			pos += rem
			break
		var n := (hit.normal as Vector3).normalized()
		var into_step := rem.dot(n)
		if into_step < 0.0:
			var perp := (pos - (hit.position as Vector3)).dot(n)
			var frac := clampf(maxf(perp - RADIUS, 0.0) / -into_step, 0.0, 1.0)
			pos += rem * frac
			rem = rem * (1.0 - frac)
			var post_perp := (pos - (hit.position as Vector3)).dot(n)
			if post_perp < RADIUS:
				pos += n * (RADIUS - post_perp)
			rem -= n * rem.dot(n)
		else:
			pos += rem
			rem = Vector3.ZERO
		var into := _velocity.dot(n)
		if into < 0.0:
			_velocity -= n * into
	global_position = pos


## Gives `p` what this is, and goes.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	queue_free()
