class_name Pickup
extends Area3D
## One relic lying in the city, for whoever takes it first: a tall thin wisp in its tier's colour, with a look-at
## label showing its title and blurb, and an [E] prompt at arm's length.

const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const RADIUS := 0.25 ## visual and collision clearance radius
const GRAVITY := 24.0 ## m/s^2 fall acceleration when unsupported
const SUPPORT_REACH := RADIUS + 0.08 ## how far down a pickup looks for ground under it
const WISP_BOTTOM_RADIUS := 0.24 ## m
const WISP_TOP_RADIUS := 0.06 ## m
const WISP_HEIGHT := 9.0 ## m
const WISP_RANGE := 160.0 ## m the wisp stays visible across the water
const WISP_FADE_MARGIN := 25.0 ## m smooth fade before WISP_RANGE
const LOOK_RANGE := 6.0 ## m from the local camera the label appears
const LOOK_ANGLE := deg_to_rad(15.0) ## aiming cone around the local camera
const PROMPT_RANGE := 2.5 ## m the [E] prompt is appended
const LABEL_HEIGHT := 2.0 ## m above the pickup

var what: StringName = &"relic"
var value: Variant ## the relic's id
var pull := Vector3.ZERO ## m/s^2 acceleration applied this physics frame by magnets

var _velocity := Vector3.ZERO
var _label: Label3D
var _core: Node3D
var _clock := 0.0
var _title := ""
var _blurb := ""


## The shared relic artifact look: hovering faceted core, dark plinth ring, and a soft 160 m tapered wisp.
static func make_visual(color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = &"Visual"

	var core := MeshInstance3D.new()
	core.name = &"Core"
	var sphere := SphereMesh.new()
	sphere.radial_segments = 4
	sphere.rings = 2
	sphere.radius = 0.24
	sphere.height = 0.48
	core.mesh = sphere
	core.position.y = 1.1
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = color
	core_mat.emission_enabled = true
	core_mat.emission = color
	core.material_override = core_mat
	_fade_range(core)
	root.add_child(core)

	var ring := MeshInstance3D.new()
	ring.name = &"PlinthRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.55
	torus.rings = 8
	torus.ring_segments = 4
	ring.mesh = torus
	ring.position.y = 0.08
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.14, 0.15, 0.16)
	ring_mat.metallic = 0.6
	ring_mat.roughness = 0.75
	ring.material_override = ring_mat
	_fade_range(ring)
	root.add_child(ring)

	var wisp := MeshInstance3D.new()
	wisp.name = &"Wisp"
	var cylinder := CylinderMesh.new()
	cylinder.bottom_radius = WISP_BOTTOM_RADIUS
	cylinder.top_radius = WISP_TOP_RADIUS
	cylinder.height = WISP_HEIGHT
	cylinder.radial_segments = 8
	wisp.mesh = cylinder
	wisp.position.y = WISP_HEIGHT * 0.5
	var wisp_mat := StandardMaterial3D.new()
	wisp_mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	wisp_mat.emission_enabled = true # read at night and in the shade
	wisp_mat.emission = color
	wisp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wisp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wisp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wisp.material_override = wisp_mat
	wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fade_range(wisp)
	root.add_child(wisp)
	return root


static func _fade_range(mesh: MeshInstance3D) -> void:
	mesh.visibility_range_end = WISP_RANGE
	mesh.visibility_range_end_margin = WISP_FADE_MARGIN
	mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _ready() -> void:
	add_to_group(&"pickup")
	var relic := Relics.make(value)
	var color: Color = relic.color() if relic != null else Color.WHITE
	if relic != null:
		_title = relic.title()
		_blurb = relic.blurb()
	var visual := make_visual(color)
	add_child(visual)
	_core = visual.get_node(^"Core") as Node3D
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


func _process(dt: float) -> void:
	if _core == null:
		return
	_clock += dt
	_core.position.y = 1.1 + sin(_clock * 1.6) * 0.08
	_core.rotation.y += dt * 0.8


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
